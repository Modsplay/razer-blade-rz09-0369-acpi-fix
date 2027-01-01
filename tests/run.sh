#!/usr/bin/env bash
# Checks that need neither root nor the laptop.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
# The test supplies its own stand-ins for the kernel headers.
sed '/^#include </d' module/rz09_0369_acpi.c > "$tmp/module_under_test.h"
"${CC:-cc}" -std=gnu11 -Wall -Wextra -Wno-unused-parameter -Werror -I"$tmp" tests/test_handler.c -o "$tmp/test"
"$tmp/test"
for f in scripts/*.sh tests/*.sh; do bash -n "$f"; done
# shellcheck source=scripts/common.sh
source scripts/common.sh
grep -qx "PACKAGE_NAME=\"$DKMS_NAME\"" module/dkms.conf
grep -qx "PACKAGE_VERSION=\"$DKMS_VERSION\"" module/dkms.conf
grep -qx "BUILT_MODULE_NAME\[0\]=\"$MODULE\"" module/dkms.conf
echo 'script checks passed'
