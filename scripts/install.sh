#!/usr/bin/env bash
set -euo pipefail

EXPECTED_PRODUCT='Blade 15 Base Model (Early 2021) - RZ09-0369'
EXPECTED_VENDOR='Razer'
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/common.sh
source "${ROOT_DIR}/scripts/common.sh"

[[ ${EUID} -ne 0 ]] || fail 'Run this script as your normal user; it invokes sudo when needed.'
[[ -r /sys/class/dmi/id/product_name ]] || fail 'DMI product information is unavailable.'
product="$(< /sys/class/dmi/id/product_name)"
vendor="$(< /sys/class/dmi/id/sys_vendor)"
[[ "$product" == "$EXPECTED_PRODUCT" ]] || fail "Unsupported product: $product"
[[ "$vendor" == "$EXPECTED_VENDOR" ]] || fail "Unsupported vendor: $vendor"

for cmd in dkms make modinfo modprobe journalctl sudo; do need "$cmd"; done
[[ -d "/lib/modules/$(uname -r)/build" ]] || fail "Kernel headers for $(uname -r) are not installed."

printf 'Detected supported laptop: %s\n' "$product"
printf 'This builds and loads a small kernel module. It does not flash firmware\n'
printf 'or replace any ACPI table.\n'
if legacy_present; then
    printf 'It also removes the DSDT override left by version 1 and rebuilds the boot images.\n'
fi
printf 'Continue? [y/N] '
read -r answer
[[ "$answer" =~ ^[Yy]$ ]] || exit 0

remove_legacy

if [[ -n "$(dkms status -m "$DKMS_NAME" -v "$DKMS_VERSION")" ]]; then
    sudo dkms remove -m "$DKMS_NAME" -v "$DKMS_VERSION" --all
fi
sudo install -d -m 0755 "$SRC_DEST"
sudo install -m 0644 "$ROOT_DIR"/module/{rz09_0369_acpi.c,Makefile,dkms.conf} "$SRC_DEST/"
sudo dkms add -m "$DKMS_NAME" -v "$DKMS_VERSION"

# Cover every installed kernel, so switching kernels keeps the fix.
for build in /lib/modules/*/build; do
    [[ -d "$build" ]] || continue
    kver="$(basename "$(dirname "$build")")"
    if ! sudo dkms install -m "$DKMS_NAME" -v "$DKMS_VERSION" -k "$kver"; then
        [[ "$kver" != "$(uname -r)" ]] || fail "The module does not build for the running kernel."
        printf 'warning: not installed for kernel %s\n' "$kver" >&2
    fi
done

if [[ -d "/sys/module/$MODULE" ]]; then sudo modprobe -r "$MODULE"; fi
sudo modprobe "$MODULE" || fail 'The module did not load. With Secure Boot on, its DKMS signing key must be enrolled first.'

printf '\nInstalled and loaded. It loads by itself on later boots.\n'
if override_active; then
    printf 'This boot still uses the old DSDT override. Reboot before testing.\n'
fi
printf 'Suspend, wake the laptop, then run: %s/scripts/verify.sh\n' "$ROOT_DIR"
