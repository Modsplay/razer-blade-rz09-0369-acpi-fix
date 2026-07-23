#!/usr/bin/env bash
set -euo pipefail
AML='/usr/lib/firmware/acpi/DSDT.aml'
HOOK='/etc/initramfs-tools/hooks/rz09-0369-acpi-override'
command -v sudo >/dev/null || { echo 'sudo is required' >&2; exit 1; }
command -v update-initramfs >/dev/null || { echo 'update-initramfs is required' >&2; exit 1; }
sudo rm -f "$AML" "$HOOK"
sudo update-initramfs -u -k all
echo 'Override removed. Reboot to return to the firmware DSDT.'
