#!/usr/bin/env bash
set -euo pipefail
echo 'Loaded DSDT:'
sudo dmesg | grep -iE 'ACPI.*override|Table Upgrade|DSDT' || true
echo
echo 'Current-boot matching errors:'
sudo journalctl -k -b | grep -E 'VRTC|SystemCMOS|RTEC|AE_NOT_EXIST|While executing method' || true
