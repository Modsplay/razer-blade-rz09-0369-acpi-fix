#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
need sudo

if [[ -d "/sys/module/$MODULE" ]]; then sudo modprobe -r "$MODULE"; fi
if command -v dkms >/dev/null && [[ -n "$(dkms status -m "$DKMS_NAME" -v "$DKMS_VERSION")" ]]; then
    sudo dkms remove -m "$DKMS_NAME" -v "$DKMS_VERSION" --all
fi
sudo rm -rf "$SRC_DEST"
remove_legacy
echo 'Removed.'
if override_active; then echo 'Reboot to return to the firmware DSDT.'; fi
