#!/usr/bin/env bash
set -euo pipefail

EXPECTED_PRODUCT='Blade 15 Base Model (Early 2021) - RZ09-0369'
EXPECTED_VENDOR='Razer'
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="${ROOT_DIR}/build"
FIRMWARE_DIR='/usr/lib/firmware/acpi'
AML_DEST="${FIRMWARE_DIR}/DSDT.aml"
# shellcheck source=scripts/initramfs-common.sh
source "${ROOT_DIR}/scripts/initramfs-common.sh"

fail() { printf 'error: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || fail "Missing command: $1"; }

[[ ${EUID} -ne 0 ]] || fail 'Run this script as your normal user; it invokes sudo when needed.'
[[ -r /sys/class/dmi/id/product_name ]] || fail 'DMI product information is unavailable.'

product="$(< /sys/class/dmi/id/product_name)"
vendor="$(< /sys/class/dmi/id/sys_vendor)"
[[ "$product" == "$EXPECTED_PRODUCT" ]] || fail "Unsupported product: $product"
[[ "$vendor" == "$EXPECTED_VENDOR" ]] || fail "Unsupported vendor: $vendor"

for cmd in acpidump acpixtract iasl cpio update-initramfs python3 sudo; do need "$cmd"; done
[[ -r "/boot/config-$(uname -r)" ]] || fail "Cannot read /boot/config-$(uname -r)"
grep -qx 'CONFIG_ACPI_TABLE_UPGRADE=y' "/boot/config-$(uname -r)" || fail 'Kernel lacks CONFIG_ACPI_TABLE_UPGRADE=y'
generator="$(detect_initramfs_generator)" || fail 'Cannot tell whether dracut or initramfs-tools provides update-initramfs.'
case "$generator" in
    dracut) list_cmd=lsinitrd ;;
    initramfs-tools) list_cmd=lsinitramfs ;;
esac
need "$list_cmd"

printf 'Detected supported laptop: %s\n' "$product"
printf 'Initramfs generator: %s\n' "$generator"
printf 'This modifies the Linux initramfs only; it does not flash firmware.\n'
printf 'A bad ACPI override can prevent Linux from booting. Continue? [y/N] '
read -r answer
[[ "$answer" =~ ^[Yy]$ ]] || exit 0

rm -rf "$WORK_DIR"
mkdir -p "$WORK_DIR"
cd "$WORK_DIR"

sudo acpidump -o tables.dat
acpixtract -a tables.dat >/dev/null
[[ -f dsdt.dat ]] || fail 'acpidump did not produce dsdt.dat'

shopt -s nullglob
ssdts=(ssdt*.dat)
if ((${#ssdts[@]})); then
    iasl -e "${ssdts[@]}" -d dsdt.dat
else
    iasl -d dsdt.dat
fi
[[ -f dsdt.dsl ]] || fail 'iasl did not produce dsdt.dsl'
cp dsdt.dsl dsdt-original.dsl

python3 "$ROOT_DIR/scripts/patch_dsdt.py" dsdt.dsl dsdt-patched.dsl
rm -f dsdt-patched.aml dsdt-patched.hex
iasl -ve -tc dsdt-patched.dsl
[[ -s dsdt-patched.aml ]] || fail 'Compilation did not produce dsdt-patched.aml'

python3 - <<'PY'
from pathlib import Path
import struct
p = Path('dsdt-patched.aml')
data = p.read_bytes()
length = struct.unpack_from('<I', data, 4)[0]
if data[:4] != b'DSDT':
    raise SystemExit('Compiled file is not a DSDT')
if length != len(data):
    raise SystemExit(f'Header length {length} differs from file length {len(data)}')
if sum(data) % 256:
    raise SystemExit('Compiled AML checksum is invalid')
print(f'Validated AML: {len(data)} bytes, OEM revision 0x{struct.unpack_from("<I", data, 24)[0]:08X}')
PY

sudo mkdir -p "$FIRMWARE_DIR"
if [[ -f "$AML_DEST" ]]; then
    sudo cp -a "$AML_DEST" "${AML_DEST}.backup.$(date +%Y%m%d%H%M%S)"
fi
sudo install -m 0644 dsdt-patched.aml "$AML_DEST"

if [[ "$generator" == dracut ]]; then
    # dracut ignores initramfs-tools hooks; drop one left by an older installer.
    sudo rm -f "$HOOK_DEST"
    sudo mkdir -p "$(dirname "$DRACUT_CONF_DEST")"
    dracut_acpi_conf "$FIRMWARE_DIR" | sudo tee "$DRACUT_CONF_DEST" >/dev/null
    sudo chmod 0644 "$DRACUT_CONF_DEST"
else
    sudo rm -f "$DRACUT_CONF_DEST"
    sudo tee "$HOOK_DEST" >/dev/null <<'EOF'
#!/bin/sh
set -e
PREREQ=""
prereqs() { echo "$PREREQ"; }
case "$1" in
    prereqs) prereqs; exit 0 ;;
esac
. /usr/share/initramfs-tools/hook-functions
WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT
mkdir -p "$WORKDIR/kernel/firmware/acpi"
cp /usr/lib/firmware/acpi/DSDT.aml "$WORKDIR/kernel/firmware/acpi/DSDT.aml"
(
    cd "$WORKDIR"
    find kernel -print0 | cpio --null -H newc --create > "$WORKDIR/acpi-override.cpio"
)
prepend_earlyinitramfs "$WORKDIR/acpi-override.cpio"
EOF
    sudo chmod 0755 "$HOOK_DEST"
fi
sudo update-initramfs -u -k "$(uname -r)"

# Do not trust the exit status alone: confirm the table is in the image.
image="/boot/initrd.img-$(uname -r)"
listing="$(sudo "$list_cmd" "$image")" || fail "Cannot list $image"
listing_has_override <<< "$listing" || fail "$image does not contain the DSDT override. Run scripts/uninstall.sh to roll back."
printf 'Confirmed: %s contains the DSDT override.\n' "$image"

printf '\nInstalled successfully. Reboot, then run:\n'
printf "  sudo dmesg | grep -iE 'ACPI.*override|Table Upgrade|DSDT'\n"
printf 'Expected: Table Upgrade and Physical table override.\n'
