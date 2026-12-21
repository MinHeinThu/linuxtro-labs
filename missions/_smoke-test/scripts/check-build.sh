#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../cli/lib/grading.sh
source "${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh"

TARGET="/var/tmp/lt_smoke_test/workspace/ready.txt"

if [[ -f "${TARGET}" ]]; then
  check_pass "Marker file exists at ${TARGET}"
else
  check_fail "Marker file missing at ${TARGET}" "Create the expected marker file inside /var/tmp/lt_smoke_test/workspace"
fi

if [[ -f "${TARGET}" ]] && grep -qx 'OK' "${TARGET}"; then
  check_pass "Marker file contains expected readiness value (OK)"
else
  check_fail "Marker file does not contain exact line 'OK'" "Inspect file contents with cat ${TARGET}"
fi

check_summary "_smoke-test" "build"
