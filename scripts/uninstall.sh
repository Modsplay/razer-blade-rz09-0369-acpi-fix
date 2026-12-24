#!/usr/bin/env bash
set -euo pipefail
AML='/usr/lib/firmware/acpi/DSDT.aml'
# shellcheck source=scripts/initramfs-common.sh
source "$(dirname "${BASH_SOURCE[0]}")/initramfs-common.sh"
command -v sudo >/dev/null || { echo 'sudo is required' >&2; exit 1; }
command -v update-initramfs >/dev/null || { echo 'update-initramfs is required' >&2; exit 1; }
# Remove the files of both generators, in case the system switched between them.
sudo rm -f "$AML" "$HOOK_DEST" "$DRACUT_CONF_DEST"
sudo update-initramfs -u -k all
echo 'Override removed. Reboot to return to the firmware DSDT.'
