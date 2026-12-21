#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../cli/lib/grading.sh
source "${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh"

TARGET="/var/tmp/lt_smoke_test/workspace/ready.txt"

if [[ -f "${TARGET}" ]] && grep -qx 'OK' "${TARGET}"; then
  check_pass "Readiness marker restored to OK"
else
  check_fail "Readiness marker is not set to OK" "Check /var/tmp/lt_smoke_test/workspace/ready.txt"
fi

if [[ -f "${TARGET}" ]] && ! grep -q 'BROKEN' "${TARGET}"; then
  check_pass "No BROKEN state remaining in marker file"
else
  check_fail "BROKEN state still present in marker file" "Replace the broken state cleanly"
fi

check_summary "_smoke-test" "incident"
