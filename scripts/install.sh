#!/usr/bin/env bash
set -euo pipefail

EXPECTED_PRODUCT='Blade 15 Base Model (Early 2021) - RZ09-0369'
EXPECTED_VENDOR='Razer'
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="${ROOT_DIR}/build"

fail() { printf 'error: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || fail "Missing command: $1"; }

[[ ${EUID} -ne 0 ]] || fail 'Run this script as your normal user; it invokes sudo when needed.'
[[ -r /sys/class/dmi/id/product_name ]] || fail 'DMI product information is unavailable.'

product="$(< /sys/class/dmi/id/product_name)"
vendor="$(< /sys/class/dmi/id/sys_vendor)"
[[ "$product" == "$EXPECTED_PRODUCT" ]] || fail "Unsupported product: $product"
[[ "$vendor" == "$EXPECTED_VENDOR" ]] || fail "Unsupported vendor: $vendor"

# CachyOS ships an update-initramfs wrapper, so look for initramfs-tools itself.
if [[ -r /usr/share/initramfs-tools/hook-functions ]]; then
    BACKEND='initramfs-tools'
elif command -v mkinitcpio >/dev/null 2>&1; then
    BACKEND='mkinitcpio'
else
    fail 'Neither initramfs-tools nor mkinitcpio was found.'
fi
# shellcheck source=/dev/null
source "$ROOT_DIR/scripts/backend-${BACKEND}.sh"

for cmd in acpidump acpixtract iasl cpio python3 sudo; do need "$cmd"; done

kernel_config() {
    if [[ -r "/boot/config-$(uname -r)" ]]; then
        cat "/boot/config-$(uname -r)"
    elif [[ -r /proc/config.gz ]]; then
        gzip -dc /proc/config.gz
    else
        fail 'Cannot find the running kernel configuration.'
    fi
}
# Not grep -q: closing the pipe early would trip pipefail.
kernel_config | grep -x 'CONFIG_ACPI_TABLE_UPGRADE=y' >/dev/null || fail 'Kernel lacks CONFIG_ACPI_TABLE_UPGRADE=y'
backend_preflight

printf 'Detected supported laptop: %s\n' "$product"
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

backend_install "$WORK_DIR/dsdt-patched.aml"

printf '\nInstalled successfully. Reboot, then run:\n'
printf "  sudo dmesg | grep -iE 'ACPI.*override|Table Upgrade|DSDT'\n"
printf 'Expected: Table Upgrade and Physical table override.\n'
