#!/usr/bin/env bash
# check-incident.sh — Per-criterion end-state & behavioral grading for 08-bash-ops-scripting (Stage 4 Incident).
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh" ]]; then
  GRADING_LIB="${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh"
elif [[ -f "${LT_LAB_HOME:-/opt/lt-lab}/lib/grading.sh" ]]; then
  GRADING_LIB="${LT_LAB_HOME:-/opt/lt-lab}/lib/grading.sh"
else
  GRADING_LIB="$(cd "${SCRIPT_DIR}/../../../.." && pwd)/cli/lib/grading.sh"
fi
# shellcheck source=/dev/null
source "${GRADING_LIB}"

MISSION_ID="08-bash-ops-scripting"
TARGET="/srv/lt_bashops/incident/ops-rollup.sh"
LIVE_OUT="/srv/lt_bashops/incident/out"
LIVE_REPORT="${LIVE_OUT}/daily-rollup.txt"
LIVE_SUM="${LIVE_OUT}/daily-rollup.txt.sha256"
LOCK_FILE="/var/tmp/lt_bashops_inc.lock"

CHECK_TMP="$(mktemp -d /var/tmp/lt_bashops_check.XXXXXX)"
trap 'rm -rf -- "${CHECK_TMP}"' EXIT

verify_sha256_file() {
  local dir="$1"
  local file="$2"
  if command -v sha256sum >/dev/null 2>&1; then
    (cd "${dir}" && sha256sum -c "${file}" >/dev/null 2>&1)
  else
    (cd "${dir}" && shasum -a 256 -c "${file}" >/dev/null 2>&1)
  fi
}

octal_perm() {
  if stat -c '%a' "$1" >/dev/null 2>&1; then
    stat -c '%a' "$1"
  else
    stat -f '%Lp' "$1"
  fi
}

# 1. Script exists, shebang, executable, & NOT world-writable (security check)
if [[ ! -f "${TARGET}" ]]; then
  check_fail "Script exists with safe permissions (not world-writable)" \
    "Expected ${TARGET} to exist."
else
  first_line="$(head -n 1 "${TARGET}")"
  perm="$(octal_perm "${TARGET}")"
  if [[ "${first_line}" != "#!"*bash* ]]; then
    check_fail "Script exists with safe permissions (not world-writable)" \
      "First line should be #!/usr/bin/env bash."
  elif [[ ! -x "${TARGET}" ]]; then
    check_fail "Script exists with safe permissions (not world-writable)" \
      "Make ${TARGET} executable (e.g. chmod 755)."
  elif (( (8#${perm} & 2) != 0 )); then
    check_fail "Script is not world-writable (security check: current mode ${perm})" \
      "Remove world-write permission on ${TARGET} (e.g. chmod 755)."
  else
    check_pass "Script exists at ${TARGET} with bash shebang and safe permissions (${perm})"
  fi
fi

# 2. Syntax validation (bash -n)
if [[ -f "${TARGET}" ]] && bash -n "${TARGET}" 2>/dev/null; then
  check_pass "Syntax validation passed (bash -n)"
else
  check_fail "Syntax validation passed (bash -n)" \
    "Run 'bash -n ${TARGET}' to inspect syntax errors."
fi

# 3. Strict mode (set -euo pipefail) & EXIT trap active
if [[ -f "${TARGET}" ]]; then
  active_code="$(grep -v '^[[:space:]]*#' "${TARGET}" || true)"
  has_e=0; has_u=0; has_pf=0; has_trap=0
  printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*set([[:space:]]+[^#]*[[:space:]]|[[:space:]]+)(-[a-zA-Z]*e[a-zA-Z]*|-[a-zA-Z]*o[[:space:]]+errexit)([[:space:]]|$)' && has_e=1
  printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*set([[:space:]]+[^#]*[[:space:]]|[[:space:]]+)(-[a-zA-Z]*u[a-zA-Z]*|-[a-zA-Z]*o[[:space:]]+nounset)([[:space:]]|$)' && has_u=1
  printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*set([[:space:]]+[^#]*[[:space:]]|[[:space:]]+)-[a-zA-Z]*o[[:space:]]+pipefail([[:space:]]|$)' && has_pf=1
  printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*trap[[:space:]].*EXIT' && has_trap=1

  if [[ "${has_e}" -eq 1 && "${has_u}" -eq 1 && "${has_pf}" -eq 1 && "${has_trap}" -eq 1 ]]; then
    check_pass "Strict mode (set -euo pipefail) and EXIT trap are enabled"
  else
    missing=""
    [[ "${has_e}" -eq 0 ]] && missing="${missing} -e"
    [[ "${has_u}" -eq 0 ]] && missing="${missing} -u"
    [[ "${has_pf}" -eq 0 ]] && missing="${missing} pipefail"
    [[ "${has_trap}" -eq 0 ]] && missing="${missing} EXIT-trap"
    check_fail "Strict mode (set -euo pipefail) and EXIT trap are enabled" \
      "Missing active directive(s):${missing}."
  fi
else
  check_fail "Strict mode (set -euo pipefail) and EXIT trap are enabled" \
    "Script ${TARGET} is missing."
fi

# 4. Negative anti-pattern / security check
if [[ -f "${TARGET}" ]]; then
  active_code="$(grep -v '^[[:space:]]*#' "${TARGET}" || true)"
  if printf '%s\n' "${active_code}" | grep -Eq '(^|[[:space:];|&])eval[[:space:]]'; then
    check_fail "No unsafe eval, ls-loop anti-pattern, or disabled strict mode" \
      "Remove eval from ${TARGET}."
  elif printf '%s\n' "${active_code}" | grep -Eq 'for[[:space:]].*in[[:space:]]+(\$\(ls|`ls)[[:space:]]'; then
    check_fail "No unsafe eval, ls-loop anti-pattern, or disabled strict mode" \
      "Replace 'for ... in \$(ls ...)' with safe globbing (shopt -s nullglob) or find -print0."
  elif printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*set[[:space:]]+\+[a-zA-Z]*[eu]'; then
    check_fail "No unsafe eval, ls-loop anti-pattern, or disabled strict mode" \
      "Do not disable strict mode with set +e / set +u."
  else
    check_pass "No unsafe eval, ls-loop anti-pattern, or disabled strict mode"
  fi
else
  check_fail "No unsafe eval, ls-loop anti-pattern, or disabled strict mode" \
    "Script ${TARGET} is missing."
fi

# 5. Stale lockfile & leaked temp dirs removed
shopt -s nullglob
leaked_inc=( /var/tmp/lt_bashops_inc_tmp.* )
if [[ ! -e "${LOCK_FILE}" && "${#leaked_inc[@]}" -eq 0 ]]; then
  check_pass "No stale lockfile (${LOCK_FILE}) or leaked temp dirs under /var/tmp/lt_bashops_inc_tmp.*"
else
  check_fail "No stale lockfile (${LOCK_FILE}) or leaked temp dirs under /var/tmp/lt_bashops_inc_tmp.*" \
    "Remove stale runtime artifacts in /var/tmp and ensure your EXIT trap cleans both lockfile and temp dir."
fi

# 6. Live production report & relative SHA-256 checksum
expected_live="${CHECK_TMP}/expected_live.txt"
cat > "${expected_live}" <<'EOF'
auth service.log.gz: 3
billing worker.log.gz: 5
clean health.log.gz: 0
edge proxy.log.gz: 2
TOTAL_ERRORS: 10
EOF

if [[ -f "${LIVE_REPORT}" && -f "${LIVE_SUM}" ]] \
   && diff -u "${expected_live}" "${LIVE_REPORT}" >/dev/null 2>&1 \
   && verify_sha256_file "${LIVE_OUT}" "daily-rollup.txt.sha256"; then
  check_pass "Live production rollup (${LIVE_REPORT}) and checksum verified accurately"
else
  check_fail "Live production rollup (${LIVE_REPORT}) and checksum verified accurately" \
    "Inspect ${LIVE_REPORT} and test '(cd ${LIVE_OUT} && sha256sum -c daily-rollup.txt.sha256)'."
fi

# 7. Isolated Behavioral Test: Dynamic logs with spaces & zero-error file (prevents hardcoding)
if [[ -x "${TARGET}" ]]; then
  dyn_src="${CHECK_TMP}/logs with spaces"
  dyn_out="${CHECK_TMP}/out with spaces"
  mkdir -p "${dyn_src}"

  printf 'INFO ok\nERROR one\nERROR two\nERROR three\nERROR four\n' | gzip -c > "${dyn_src}/alpha service.log.gz"
  printf 'INFO ok\nINFO healthy\n' | gzip -c > "${dyn_src}/beta zero.log.gz"
  printf 'WARN high cpu\nERROR five\n' | gzip -c > "${dyn_src}/gamma api.log.gz"

  expected_dyn="${CHECK_TMP}/expected_dyn.txt"
  cat > "${expected_dyn}" <<'EOF'
alpha service.log.gz: 4
beta zero.log.gz: 0
gamma api.log.gz: 1
TOTAL_ERRORS: 5
EOF

  if "${TARGET}" "${dyn_src}" "${dyn_out}" >/dev/null 2>&1 \
     && [[ -f "${dyn_out}/daily-rollup.txt" && -f "${dyn_out}/daily-rollup.txt.sha256" ]] \
     && diff -u "${expected_dyn}" "${dyn_out}/daily-rollup.txt" >/dev/null 2>&1 \
     && verify_sha256_file "${dyn_out}" "daily-rollup.txt.sha256"; then
    check_pass "Behavioral test: handles dynamic logs, spaces in paths/names, and 0-ERROR logs"
  else
    check_fail "Behavioral test: handles dynamic logs, spaces in paths/names, and 0-ERROR logs" \
      "Script failed or produced wrong output on an isolated test set with spaces and a 0-ERROR log. Trace with 'bash -x'."
  fi
else
  check_fail "Behavioral test: handles dynamic logs, spaces in paths/names, and 0-ERROR logs" \
    "Make ${TARGET} executable first."
fi

# 8. Isolated Behavioral Test: Corrupted .log.gz must fail loudly (pipefail) + atomic output + trap cleanup
if [[ -x "${TARGET}" ]]; then
  bad_src="${CHECK_TMP}/corrupt_logs"
  bad_out="${CHECK_TMP}/corrupt_out"
  mkdir -p "${bad_src}" "${bad_out}"

  printf 'INFO ok\nERROR real\n' | gzip -c > "${bad_src}/good api.log.gz"
  printf 'NOT_A_VALID_GZIP_STREAM_CORRUPTED_DATA\n' > "${bad_src}/broken feed.log.gz"

  if "${TARGET}" "${bad_src}" "${bad_out}" >/dev/null 2>&1; then
    check_fail "Failure propagation: corrupted .log.gz exits non-zero, writes no partial report, and cleans up" \
      "Script exited 0 on a corrupted .log.gz! Ensure pipefail is active and no '|| true' hides gzip failures."
  else
    leaked_after_fail=( /var/tmp/lt_bashops_inc_tmp.* )
    if [[ -e "${bad_out}/daily-rollup.txt" ]]; then
      check_fail "Failure propagation: corrupted .log.gz exits non-zero, writes no partial report, and cleans up" \
        "Script failed as expected, but left a partial ${bad_out}/daily-rollup.txt. Stage in TMP_DIR before moving."
    elif [[ -e "${LOCK_FILE}" || "${#leaked_after_fail[@]}" -ne 0 ]]; then
      check_fail "Failure propagation: corrupted .log.gz exits non-zero, writes no partial report, and cleans up" \
        "Script exited non-zero, but left lockfile or temp dir behind! Fix your EXIT trap cleanup."
    else
      check_pass "Failure propagation: corrupted .log.gz exits non-zero, writes no partial report, and cleans up"
    fi
  fi
else
  check_fail "Failure propagation: corrupted .log.gz exits non-zero, writes no partial report, and cleans up" \
    "Make ${TARGET} executable first."
fi

# 9. Isolated Behavioral Test: Negative input validation (missing args, missing dir, empty dir)
if [[ -x "${TARGET}" ]]; then
  neg_ok=1
  neg_reason=""

  rc_noargs=0
  err_noargs="$("${TARGET}" 2>&1 >/dev/null)" || rc_noargs=$?
  if [[ "${rc_noargs}" -eq 0 || -z "${err_noargs}" ]]; then
    neg_ok=0
    neg_reason="missing arguments exited 0 or printed nothing to stderr"
  fi

  if "${TARGET}" "${CHECK_TMP}/no_such_logs" "${CHECK_TMP}/neg_out1" >/dev/null 2>&1; then
    neg_ok=0
    neg_reason="non-existent SRC_DIR exited 0"
  fi

  empty_src="${CHECK_TMP}/empty_logs"
  mkdir -p "${empty_src}"
  if "${TARGET}" "${empty_src}" "${CHECK_TMP}/neg_out2" >/dev/null 2>&1; then
    neg_ok=0
    neg_reason="empty SRC_DIR (no *.log.gz) exited 0"
  fi

  leaked_after_neg=( /var/tmp/lt_bashops_inc_tmp.* )
  if [[ -e "${LOCK_FILE}" || "${#leaked_after_neg[@]}" -ne 0 ]]; then
    neg_ok=0
    neg_reason="negative validation run leaked lockfile or temp dir"
  fi

  if [[ "${neg_ok}" -eq 1 ]]; then
    check_pass "Negative validation: rejects missing args, missing dir, and empty log dir cleanly"
  else
    check_fail "Negative validation: rejects missing args, missing dir, and empty log dir cleanly" \
      "Failed case: ${neg_reason}."
  fi
else
  check_fail "Negative validation: rejects missing args, missing dir, and empty log dir cleanly" \
    "Make ${TARGET} executable first."
fi

check_summary "${MISSION_ID}" "incident"
