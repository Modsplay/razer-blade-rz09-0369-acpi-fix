# shellcheck shell=bash
# Arch/CachyOS backend. Sourced by install.sh and uninstall.sh.
AML_DEST='/etc/initcpio/rz09-0369-acpi/DSDT.aml'
HOOK_DEST='/etc/initcpio/install/rz09-0369-acpi'
CONF_DEST='/etc/mkinitcpio.conf.d/90-rz09-0369-acpi.conf'

rebuild_initramfs() {
    # limine-mkinitcpio also refreshes the images and hashes Limine boots from.
    if command -v limine-mkinitcpio >/dev/null 2>&1; then
        sudo limine-mkinitcpio
    else
        sudo /usr/bin/mkinitcpio -P
    fi
}

backend_preflight() {
    local base name main='' lts=''
    for base in /usr/lib/modules/*/pkgbase; do
        [[ -r "$base" ]] || continue
        name="$(< "$base")"
        if [[ "$name" == *-lts ]]; then lts="$name"; else main="$name"; fi
    done
    [[ -n "$main" ]] || fail 'Only LTS kernels are installed; those are deliberately left unpatched.'
    if [[ -n "$lts" ]]; then
        printf 'Recovery entry: %s will keep the original firmware table.\n' "$lts"
    else
        printf 'WARNING: no LTS kernel is installed, so every boot entry will use the override.\n'
    fi
}

backend_remove_files() {
    sudo rm -f "$CONF_DEST" "$HOOK_DEST" "$AML_DEST"
    if [[ -d "${AML_DEST%/*}" ]]; then
        sudo rmdir --ignore-fail-on-non-empty "${AML_DEST%/*}"
    fi
}

backend_install() {
    sudo install -D -m 0644 "$1" "$AML_DEST"
    sudo install -D -m 0644 "$ROOT_DIR/mkinitcpio/rz09-0369-acpi" "$HOOK_DEST"
    sudo install -D -m 0644 "$ROOT_DIR/mkinitcpio/90-rz09-0369-acpi.conf" "$CONF_DEST"
    if ! rebuild_initramfs; then
        printf 'Initramfs build failed; removing the override and rebuilding.\n' >&2
        backend_remove_files
        rebuild_initramfs || fail 'Rebuild after rollback also failed. Do NOT reboot until this is repaired.'
        fail 'Override was not installed; the original setup was rebuilt.'
    fi
}

backend_uninstall() {
    backend_remove_files
    rebuild_initramfs
}
