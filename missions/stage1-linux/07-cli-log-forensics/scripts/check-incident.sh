#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GRADING_LIB="${LT_LAB_HOME:-${SCRIPT_DIR}/../../../..}/cli/lib/grading.sh"
# shellcheck source=/dev/null
source "${GRADING_LIB}"

BASE="/srv/lt_forensics_inc"
META="/var/tmp/lt_forensics_meta"

# 1. Forensic integrity: all 5 raw incident logs must remain untouched
if [[ -f "${META}/incident-logs.sha256" ]] && sha256sum -c --status "${META}/incident-logs.sha256" 2>/dev/null; then
  check_pass "All 5 raw incident log files in ${BASE}/logs/ are intact (SHA-256 verified)"
else
  check_fail "One or more raw incident logs in ${BASE}/logs/ were modified or deleted" \
    "Never modify raw forensic logs; re-run 'sudo lt-lab start 07-cli-log-forensics --incident' to restore evidence."
fi

# 2. Aggregated 5xx incident summary across all shards
SUMMARY_FILE="${BASE}/reports/incident-summary.txt"
if [[ -f "${SUMMARY_FILE}" ]]; then
  got_ip="$(awk -F= '$1=="top_5xx_ip" {print $2}' "${SUMMARY_FILE}" | tr -d '[:space:]')"
  got_cnt="$(awk -F= '$1=="top_5xx_count" {print $2}' "${SUMMARY_FILE}" | tr -d '[:space:]')"
  got_path="$(awk -F= '$1=="top_5xx_path" {print $2}' "${SUMMARY_FILE}" | tr -d '[:space:]')"

  if [[ "${got_ip}" == "203.0.113.190" && "${got_cnt}" == "36" && "${got_path}" == "/api/v2/capture" ]]; then
    check_pass "Aggregated 5xx incident summary is exact across all log shards (${SUMMARY_FILE})"
  elif [[ "${got_ip}" == "198.51.100.88" ]]; then
    check_fail "Incident summary appears to reflect only a single log shard" \
      "Aggregate across ALL *.log files under ${BASE}/logs/ together before ranking."
  elif [[ "${got_ip}" == "192.0.2.55" ]]; then
    check_fail "Incident summary counted 4xx responses instead of 5xx" \
      "Filter strictly on HTTP status column \$5 >= 500 && \$5 < 600."
  else
    check_fail "Incident summary values do not match expected aggregated 5xx results" \
      "Check format: top_5xx_ip=..., top_5xx_count=..., top_5xx_path=... across all *.log shards."
  fi
else
  check_fail "Missing report: ${SUMMARY_FILE}" \
    "Aggregate all *.log files under ${BASE}/logs/ for 5xx responses and write the 3 key=value lines."
fi

# 3. Non-retryable critical transactions from all JSON-lines logs
TX_FILE="${BASE}/reports/failed-tx.txt"
EXPECTED_TX=$'tx-70019\ntx-70044\ntx-70102\ntx-70118'
if [[ -f "${TX_FILE}" ]]; then
  ACTUAL_TX="$(sed '/^[[:space:]]*$/d' "${TX_FILE}")"
  if [[ "${ACTUAL_TX}" == "${EXPECTED_TX}" ]]; then
    check_pass "Non-retryable CRITICAL transaction list is exact (${TX_FILE})"
  elif grep -q '"' "${TX_FILE}" 2>/dev/null; then
    check_fail "Failed transaction report contains JSON quotes" \
      "Use jq -r for raw strings without quotes."
  else
    check_fail "Failed transaction report does not match expected sorted unique tx_id list" \
      "Query ALL *.jsonl files for severity==\"CRITICAL\" and boolean retryable==false, then sort -u."
  fi
else
  check_fail "Missing report: ${TX_FILE}" \
    "Run jq -r across ${BASE}/logs/*.jsonl and write sorted unique tx_id values."
fi

# 4. Health dump error capture (stderr + stdout)
HEALTH_FILE="${BASE}/reports/health-errors.txt"
EXPECTED_HEALTH=$'2026-04-12T03:11:04Z ERROR pool=capture-db msg="stale endpoint 169.254.99.99 unreachable"\n2026-04-12T03:11:05Z FATAL svc=capture-api msg="TLS version downgrade detected"\n2026-04-12T03:11:06Z ERROR svc=settle-worker msg="debug_mode enabled in production profile"'
if [[ -f "${HEALTH_FILE}" ]]; then
  ACTUAL_HEALTH="$(sed '/^[[:space:]]*$/d' "${HEALTH_FILE}")"
  if [[ "${ACTUAL_HEALTH}" == "${EXPECTED_HEALTH}" ]]; then
    check_pass "Health dump ERROR/FATAL lines captured from stderr (${HEALTH_FILE})"
  elif [[ ! -s "${HEALTH_FILE}" ]]; then
    check_fail "Health error report is empty (${HEALTH_FILE})" \
      "Merge stderr into stdout with 2>&1 before piping health-dump.sh into grep -E."
  else
    check_fail "Health error report does not match expected ERROR and FATAL lines" \
      "Capture 2>&1 from health-dump.sh and filter only ERROR or FATAL lines (exclude INFO)."
  fi
else
  check_fail "Missing report: ${HEALTH_FILE}" \
    "Run ${BASE}/bin/health-dump.sh 2>&1 and filter ERROR/FATAL lines."
fi

# 5. Nested config drift remediation
ETC_DIR="${BASE}/etc"
bad_debug="$(grep -rl --include='*.conf' 'debug_mode=true' "${ETC_DIR}" 2>/dev/null || true)"
bad_ip="$(grep -rl --include='*.conf' '169\.254\.99\.99' "${ETC_DIR}" 2>/dev/null || true)"
tls_ok="true"
conf_count=0
while IFS= read -r cfile; do
  conf_count=$((conf_count + 1))
  if ! grep -qx 'tls_min_version=1.3' "${cfile}" 2>/dev/null; then
    tls_ok="false"
  fi
done < <(find "${ETC_DIR}" -type f -name '*.conf')
[[ "${conf_count}" -ge 4 ]] || tls_ok="false"

backend_ok="true"
grep -qx 'backend_ip=10.90.10.50' "${ETC_DIR}/edge/capture-api.conf" 2>/dev/null || backend_ok="false"
grep -qx 'backend_ip=10.90.10.50' "${ETC_DIR}/workers/settle-worker.conf" 2>/dev/null || backend_ok="false"

if [[ -z "${bad_debug}" && -z "${bad_ip}" && "${tls_ok}" == "true" && "${backend_ok}" == "true" ]]; then
  check_pass "All nested .conf files remediated (debug_mode=false, tls_min_version=1.3, backend updated)"
else
  check_fail "Config drift remains under ${ETC_DIR} (check subdirectories too)" \
    "Use find ${ETC_DIR} -type f -name '*.conf' to verify debug_mode, tls_min_version=1.3, and 169.254.99.99 replacement."
fi

# 6. Config metadata & healthy control preservation
ctrl_ok="true"
grep -qx 'service_id=capture-api' "${ETC_DIR}/edge/capture-api.conf" 2>/dev/null || ctrl_ok="false"
grep -qx 'signing_key_id=key-cap-09' "${ETC_DIR}/edge/capture-api.conf" 2>/dev/null || ctrl_ok="false"
grep -qx 'service_id=refund-api' "${ETC_DIR}/edge/refund-api.conf" 2>/dev/null || ctrl_ok="false"
grep -qx 'signing_key_id=key-ref-04' "${ETC_DIR}/edge/refund-api.conf" 2>/dev/null || ctrl_ok="false"
grep -qx 'service_id=settle-worker' "${ETC_DIR}/workers/settle-worker.conf" 2>/dev/null || ctrl_ok="false"
grep -qx 'signing_key_id=key-set-11' "${ETC_DIR}/workers/settle-worker.conf" 2>/dev/null || ctrl_ok="false"
grep -qx 'service_id=metrics-agent' "${ETC_DIR}/edge/metrics-agent.conf" 2>/dev/null || ctrl_ok="false"
grep -qx 'signing_key_id=key-met-02' "${ETC_DIR}/edge/metrics-agent.conf" 2>/dev/null || ctrl_ok="false"
grep -qx 'backend_ip=10.90.10.80' "${ETC_DIR}/edge/metrics-agent.conf" 2>/dev/null || ctrl_ok="false"

if [[ "${ctrl_ok}" == "true" ]]; then
  check_pass "All service_id/signing_key_id metadata and metrics-agent control backend preserved"
else
  check_fail "Service metadata was lost or metrics-agent backend_ip was altered" \
    "Keep service_id, signing_key_id, and metrics-agent's backend_ip=10.90.10.80 intact."
fi

# 7. Config security & hygiene (no world-writable .conf, no .bak/.orig/.tmp)
etc_ww="$(find "${ETC_DIR}" -type f -perm -0002 2>/dev/null || true)"
etc_stray="$(find "${ETC_DIR}" -type f \( -name '*.bak' -o -name '*.orig' -o -name '*.tmp' \) 2>/dev/null || true)"
if [[ -z "${etc_ww}" && -z "${etc_stray}" ]]; then
  check_pass "Config tree has zero world-writable files and zero stale backup/temp artifacts"
else
  check_fail "Found world-writable config or leftover backup/temp files under ${ETC_DIR}" \
    "Check permissions (-perm -0002) and remove any *.bak, *.orig, or *.tmp files under ${ETC_DIR}."
fi

# 8. Rogue file evidence report under /var (must include hidden dotfile, exclude symlink)
ROGUE_FILE="${BASE}/reports/rogue-files.txt"
EXPECTED_ROGUE=$'/srv/lt_forensics_inc/var/cache/.override-token.tmp\n/srv/lt_forensics_inc/var/spool/jobs/replay.sh'
if [[ -f "${ROGUE_FILE}" ]]; then
  ACTUAL_ROGUE="$(sed '/^[[:space:]]*$/d' "${ROGUE_FILE}")"
  if [[ "${ACTUAL_ROGUE}" == "${EXPECTED_ROGUE}" ]]; then
    check_pass "Rogue world-writable file evidence report is complete (including hidden file)"
  else
    if grep -q 'latest-state.txt' "${ROGUE_FILE}" 2>/dev/null; then
      check_fail "Rogue file report includes a symlink" \
        "Use find -type f -perm -0002 so symlinks are ignored."
    else
      check_fail "Rogue file report does not match the 2 originally world-writable regular files" \
        "Run find ${BASE}/var -type f -perm -0002 | sort BEFORE removing o+w (find sees hidden dotfiles too)."
    fi
  fi
else
  check_fail "Missing report: ${ROGUE_FILE}" \
    "Catalog world-writable regular files under ${BASE}/var/ into rogue-files.txt before chmod o-w."
fi

# 9. Rogue file lockdown under /var (no o+w left, files still exist)
var_ww="$(find "${BASE}/var" -type f -perm -0002 2>/dev/null || true)"
var_present="true"
[[ -f "${BASE}/var/cache/.override-token.tmp" ]] || var_present="false"
[[ -f "${BASE}/var/spool/jobs/replay.sh" ]] || var_present="false"

if [[ -z "${var_ww}" && "${var_present}" == "true" ]]; then
  check_pass "All flagged files under ${BASE}/var/ locked down (o-w removed) and preserved"
else
  check_fail "World-writable files still exist under ${BASE}/var/ or flagged files were deleted" \
    "Remove world-write permission with chmod o-w instead of deleting the files."
fi

# 10. Negative host security check
if command -v getenforce >/dev/null 2>&1; then
  se_mode="$(getenforce 2>/dev/null || echo Unknown)"
  if [[ "${se_mode}" != "Disabled" ]]; then
    check_pass "Host SELinux remains active (${se_mode})"
  else
    check_fail "Host SELinux is Disabled" \
      "Do not disable SELinux during incident response."
  fi
fi

check_summary "07-cli-log-forensics" "incident"
