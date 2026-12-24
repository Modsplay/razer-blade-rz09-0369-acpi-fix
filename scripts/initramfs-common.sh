# shellcheck shell=bash
# Shared by install.sh and uninstall.sh; source it, do not run it.

HOOK_DEST='/etc/initramfs-tools/hooks/rz09-0369-acpi-override'
DRACUT_CONF_DEST='/etc/dracut.conf.d/90-rz09-0369-acpi-override.conf'

# Print which generator really builds the initramfs: "dracut" or
# "initramfs-tools". Debian/Ubuntu's dracut package ships its own
# update-initramfs wrapper, and initramfs-tools-core can be installed next to
# it, so the presence of a command proves nothing. Ask who owns the command.
detect_initramfs_generator() {
    local owner
    owner="$(dpkg-query -S "$(command -v update-initramfs)" 2>/dev/null)" || return 1
    case "$owner" in
        dracut:*|dracut-*:*) echo dracut ;;
        initramfs-tools:*|initramfs-tools-*:*) echo initramfs-tools ;;
        *) return 1 ;;
    esac
}

# Print the dracut settings that add the *.aml files in directory $1.
dracut_acpi_conf() {
    printf '# Installed by rz09-0369-acpi-fix\n'
    printf 'acpi_override="yes"\n'
    printf 'acpi_table_dir="%s"\n' "$1"
}

# Succeed if the image listing on stdin contains the DSDT override.
listing_has_override() {
    grep -E '(^|[[:space:]])kernel/firmware/acpi/DSDT\.aml$' >/dev/null
}
