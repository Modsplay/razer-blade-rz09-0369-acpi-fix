# shellcheck shell=bash
# Debian/Ubuntu/Pop!_OS backend. Sourced by install.sh and uninstall.sh.
FIRMWARE_DIR='/usr/lib/firmware/acpi'
AML_DEST="${FIRMWARE_DIR}/DSDT.aml"
HOOK_DEST='/etc/initramfs-tools/hooks/rz09-0369-acpi-override'

backend_preflight() { :; }

backend_install() {
    sudo mkdir -p "$FIRMWARE_DIR"
    if [[ -f "$AML_DEST" ]]; then
        sudo cp -a "$AML_DEST" "${AML_DEST}.backup.$(date +%Y%m%d%H%M%S)"
    fi
    sudo install -m 0644 "$1" "$AML_DEST"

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
    sudo update-initramfs -u -k "$(uname -r)"
}

backend_uninstall() {
    sudo rm -f "$AML_DEST" "$HOOK_DEST"
    sudo update-initramfs -u -k all
}
