#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { printf 'error: %s\n' "$*" >&2; exit 1; }
command -v sudo >/dev/null || fail 'sudo is required'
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
backend_uninstall
echo 'Override removed. Reboot to return to the firmware DSDT.'
