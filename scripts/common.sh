# shellcheck shell=bash
# shellcheck disable=SC2034
# Shared by the other scripts; source it, do not run it.

DKMS_NAME='rz09-0369-acpi-fix'
DKMS_VERSION='2.0.0'
MODULE='rz09_0369_acpi'
SRC_DEST="/usr/src/${DKMS_NAME}-${DKMS_VERSION}"

# Files written by version 1, which replaced the firmware's whole DSDT.
LEGACY_FILES=(
    /usr/lib/firmware/acpi/DSDT.aml
    /etc/initramfs-tools/hooks/rz09-0369-acpi-override
    /etc/dracut.conf.d/90-rz09-0369-acpi-override.conf
)

fail() { printf 'error: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || fail "Missing command: $1"; }

legacy_present() {
    local f
    for f in "${LEGACY_FILES[@]}"; do
        [[ -e "$f" ]] && return 0
    done
    return 1
}

# Remove version 1 and rebuild every initramfs, so no boot entry keeps it.
remove_legacy() {
    legacy_present || return 0
    need update-initramfs
    echo 'Removing the old DSDT override and rebuilding the boot images...'
    sudo rm -f "${LEGACY_FILES[@]}"
    sudo update-initramfs -u -k all
}

# Succeed if this boot is running on a replaced DSDT. Uses sudo.
override_active() {
    local log
    log="$(sudo journalctl -k -b -o cat --no-pager)" || return 1
    grep -q 'DSDT .*Physical table override' <<< "$log"
}
