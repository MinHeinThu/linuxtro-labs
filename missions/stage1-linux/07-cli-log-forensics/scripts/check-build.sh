#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GRADING_LIB="${LT_LAB_HOME:-${SCRIPT_DIR}/../../../..}/cli/lib/grading.sh"
# shellcheck source=/dev/null
source "${GRADING_LIB}"

BASE="/srv/lt_forensics"
META="/var/tmp/lt_forensics_meta"

# 1. Forensic integrity: raw logs must remain untouched
if [[ -f "${META}/build-logs.sha256" ]] && sha256sum -c --status "${META}/build-logs.sha256" 2>/dev/null; then
  check_pass "Raw forensic logs in ${BASE}/logs/ are intact (SHA-256 verified)"
else
  check_fail "Raw forensic logs in ${BASE}/logs/ were modified or missing" \
    "Never edit raw evidence logs; re-run 'sudo lt-lab start 07-cli-log-forensics' if they were altered."
fi

# 2. Top 3 HTTP 5xx client IPs
TOP_FILE="${BASE}/reports/top-5xx-ips.txt"
EXPECTED_TOP=$'29 203.0.113.44\n17 198.51.100.23\n9 192.0.2.91'
if [[ -f "${TOP_FILE}" ]]; then
  ACTUAL_TOP="$(awk 'NF > 0 {print $1, $2}' "${TOP_FILE}")"
  if [[ "${ACTUAL_TOP}" == "${EXPECTED_TOP}" ]]; then
    check_pass "Top 3 HTTP 5xx client IPs report is exact (${TOP_FILE})"
  else
    if grep -q "198.51.100.77" "${TOP_FILE}" 2>/dev/null; then
      check_fail "Top 3 HTTP 5xx report includes a non-5xx client IP" \
        "Filter strictly on the HTTP status column (\$5 >= 500 && \$5 < 600); ignore 429 rate-limit responses."
    else
      check_fail "Top 3 HTTP 5xx report counts or ordering do not match expected results" \
        "Check column \$5 for 500..599 only (watch out for 50x digits in latency/req_id) and output top 3 as '<count> <ip>'."
    fi
  fi
else
  check_fail "Missing report: ${TOP_FILE}" \
    "Use awk + sort | uniq -c | sort -rn | head -n 3 on gateway-access.log."
fi

# 3. Slow billing error trace IDs (jq)
TRACE_FILE="${BASE}/reports/slow-billing-traces.txt"
EXPECTED_TRACES=$'tr-1042\ntr-2088\ntr-3190\ntr-4405\ntr-5512'
if [[ -f "${TRACE_FILE}" ]]; then
  ACTUAL_TRACES="$(sed '/^[[:space:]]*$/d' "${TRACE_FILE}")"
  if [[ "${ACTUAL_TRACES}" == "${EXPECTED_TRACES}" ]]; then
    check_pass "Slow billing-api ERROR/FATAL trace IDs report is exact (${TRACE_FILE})"
  else
    if grep -q '"' "${TRACE_FILE}" 2>/dev/null; then
      check_fail "Slow billing trace report contains JSON quotes" \
        "Pass -r (raw output) to jq so trace IDs are written without quotes."
    else
      check_fail "Slow billing trace report does not match expected sorted unique trace IDs" \
        "Filter service==billing-api, level in (ERROR,FATAL), latency_ms >= 3000 (inclusive), and pipe to sort -u."
    fi
  fi
else
  check_fail "Missing report: ${TRACE_FILE}" \
    "Query app-events.jsonl with jq -r 'select(...) | .trace_id' and sort -u."
fi

# 4. Upstream probe stderr capture (2>&1)
PROBE_FILE="${BASE}/reports/probe-errors.txt"
EXPECTED_PROBE=$'[ERR] node=pay-backend-02 code=E_TLS_EXPIRED latency_ms=112\n[ERR] node=pay-backend-04 code=E_CONN_REFUSED latency_ms=4\n[ERR] node=ledger-sync-01 code=E_TIMEOUT latency_ms=5002'
if [[ -f "${PROBE_FILE}" ]]; then
  ACTUAL_PROBE="$(sed '/^[[:space:]]*$/d' "${PROBE_FILE}")"
  if [[ "${ACTUAL_PROBE}" == "${EXPECTED_PROBE}" ]]; then
    check_pass "Upstream probe error capture includes all [ERR] lines from stderr (${PROBE_FILE})"
  elif [[ ! -s "${PROBE_FILE}" ]]; then
    check_fail "Probe error report is empty (${PROBE_FILE})" \
      "probe-upstreams.sh writes [ERR] lines to stderr; merge stderr into stdout with 2>&1 before piping to grep."
  elif grep -q '^\[OK\]' "${PROBE_FILE}" 2>/dev/null; then
    check_fail "Probe error report includes healthy [OK] lines" \
      "Capture 2>&1 and filter only the [ERR] lines into probe-errors.txt."
  else
    check_fail "Probe error report does not match expected [ERR] lines" \
      "Run probe-upstreams.sh 2>&1 and filter lines starting with [ERR]."
  fi
else
  check_fail "Missing report: ${PROBE_FILE}" \
    "Run /srv/lt_forensics/bin/probe-upstreams.sh with 2>&1 and grep for [ERR]."
fi

# 5. Safe config remediation — upstream_host
CONF_DIR="${BASE}/conf.d"
legacy_hits="$(grep -rl 'legacy-db-01\.internal' "${CONF_DIR}"/*.conf 2>/dev/null || true)"
db_ok="true"
for svc in billing-api checkout-api ledger-worker; do
  if ! grep -qx 'upstream_host=prod-db-02.internal' "${CONF_DIR}/${svc}.conf" 2>/dev/null; then
    db_ok="false"
  fi
done
notify_ok="false"
if grep -qx 'upstream_host=mail-relay-01.internal' "${CONF_DIR}/notify-svc.conf" 2>/dev/null; then
  notify_ok="true"
fi

if [[ -z "${legacy_hits}" && "${db_ok}" == "true" && "${notify_ok}" == "true" ]]; then
  check_pass "Database configs migrated to prod-db-02.internal while preserving notify-svc.conf"
else
  check_fail "Config upstream_host remediation incomplete or altered unrelated service" \
    "Ensure billing-api, checkout-api, and ledger-worker use prod-db-02.internal and notify-svc keeps mail-relay-01.internal."
fi

# 6. Safe config remediation — tls_verify & metadata preservation
tls_false="$(grep -rl 'tls_verify=false' "${CONF_DIR}"/*.conf 2>/dev/null || true)"
meta_ok="true"
grep -qx 'auth_token_ref=vault://prod/billing/v4' "${CONF_DIR}/billing-api.conf" 2>/dev/null || meta_ok="false"
grep -qx 'auth_token_ref=vault://prod/checkout/v7' "${CONF_DIR}/checkout-api.conf" 2>/dev/null || meta_ok="false"
grep -qx 'auth_token_ref=vault://prod/ledger/v2' "${CONF_DIR}/ledger-worker.conf" 2>/dev/null || meta_ok="false"
grep -qx 'auth_token_ref=vault://prod/notify/v3' "${CONF_DIR}/notify-svc.conf" 2>/dev/null || meta_ok="false"
for svc in billing-api checkout-api ledger-worker notify-svc; do
  grep -qx 'tls_verify=true' "${CONF_DIR}/${svc}.conf" 2>/dev/null || meta_ok="false"
done

if [[ -z "${tls_false}" && "${meta_ok}" == "true" ]]; then
  check_pass "All configs enforce tls_verify=true with auth_token_ref metadata preserved"
else
  check_fail "TLS enforcement incomplete or config metadata lines were lost" \
    "Set tls_verify=true in every conf.d/*.conf file without overwriting existing auth_token_ref lines."
fi

# 7. Config directory hygiene & negative security check
stray_confs="$(find "${CONF_DIR}" -maxdepth 1 -type f ! -name '*.conf' 2>/dev/null || true)"
ww_confs="$(find "${CONF_DIR}" -type f -perm -0002 2>/dev/null || true)"
if [[ -z "${stray_confs}" && -z "${ww_confs}" ]]; then
  check_pass "Config directory has zero stray backup/temp files and no world-writable configs"
else
  check_fail "Found stray non-.conf files or world-writable permissions inside ${CONF_DIR}" \
    "Remove any *.bak/*.tmp files in conf.d/ and verify permissions with ls -la ${CONF_DIR}."
fi

# 8. Forensic staging audit report (evidence collected before chmod)
WW_FILE="${BASE}/reports/world-writable.txt"
EXPECTED_WW=$'/srv/lt_forensics/staging/cache/edge/session-dump.dat\n/srv/lt_forensics/staging/releases/v2.4/hook.sh\n/srv/lt_forensics/staging/templates/override.env'
if [[ -f "${WW_FILE}" ]]; then
  ACTUAL_WW="$(sed '/^[[:space:]]*$/d' "${WW_FILE}")"
  if [[ "${ACTUAL_WW}" == "${EXPECTED_WW}" ]]; then
    check_pass "World-writable staging audit report matches all 3 sorted regular files (${WW_FILE})"
  else
    if grep -q 'current-manifest.txt' "${WW_FILE}" 2>/dev/null; then
      check_fail "Audit report includes a symlink (not a regular file)" \
        "Use -type f with find so symlinks are excluded."
    else
      check_fail "Audit report does not match the 3 originally world-writable regular files" \
        "Record sorted absolute paths from 'find /srv/lt_forensics/staging -type f -perm -0002 | sort' before running chmod."
    fi
  fi
else
  check_fail "Missing report: ${WW_FILE}" \
    "Find world-writable regular files under staging/ and save sorted absolute paths first."
fi

# 9. Staging permission hardening (files still exist, zero world-writable left)
remaining_ww="$(find "${BASE}/staging" -type f -perm -0002 2>/dev/null || true)"
files_present="true"
for f in \
  "${BASE}/staging/cache/edge/session-dump.dat" \
  "${BASE}/staging/releases/v2.4/hook.sh" \
  "${BASE}/staging/templates/override.env"; do
  [[ -f "${f}" ]] || files_present="false"
done

if [[ -z "${remaining_ww}" && "${files_present}" == "true" ]]; then
  check_pass "All flagged staging files hardened (o-w removed) and preserved on disk"
else
  check_fail "World-writable regular files still exist in staging/ or files were deleted" \
    "Remove world-write permission (chmod o-w) without deleting the files."
fi

# 10. Negative host security check (SELinux not disabled)
if command -v getenforce >/dev/null 2>&1; then
  se_mode="$(getenforce 2>/dev/null || echo Unknown)"
  if [[ "${se_mode}" != "Disabled" ]]; then
    check_pass "Host SELinux remains active (${se_mode})"
  else
    check_fail "Host SELinux is Disabled" \
      "Do not disable SELinux during troubleshooting."
  fi
fi

check_summary "07-cli-log-forensics" "build"
