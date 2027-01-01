#!/usr/bin/env bash
# Report whether the fix is active and whether the last wake was clean.
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
status=0

if [[ -d "/sys/module/$MODULE" ]]; then
    echo 'ok: module loaded'
else
    echo 'PROBLEM: module not loaded'; status=1
fi
if override_active; then
    echo 'PROBLEM: this boot uses a replaced DSDT; run uninstall.sh, then install.sh, and reboot'; status=1
else
    echo "ok: using the firmware's own DSDT"
fi

log="$(sudo journalctl -k -b -o cat --no-pager)"
if ! grep -q 'Waking up from system sleep state' <<< "$log"; then
    echo 'not tested: no suspend/resume since boot'
    exit "$status"
fi
# Only look after the last wake; one RTEC error during boot is expected.
wake="$(awk '/Waking up from system sleep state/{out=""} {out=out $0 "\n"} END{printf "%s", out}' <<< "$log")"
if grep -E 'VRTC|SystemCMOS|RTEC|RWAK|_WAK' <<< "$wake"; then
    echo 'PROBLEM: ACPI errors after the last wake'; status=1
else
    echo 'ok: no ACPI wake errors after the last wake'
fi
exit "$status"
