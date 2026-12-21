#!/usr/bin/env bash
# Stage 4 Cold Incident end-state verification.
set -euo pipefail

# shellcheck source=../../../../cli/lib/grading.sh
source "${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh"

UNIT="lt-pulse.service"
APP_FILE="/opt/lt-pulse/server.py"
ENV_FILE="/etc/lt-pulse/pulse.env"

if systemctl is-active --quiet "${UNIT}"; then
  check_pass "${UNIT} is active (running)"
else
  check_fail "${UNIT} is not active" "Inspect 'systemctl status ${UNIT}' and 'sudo journalctl -u ${UNIT} -n 25 --no-pager'"
fi

if systemctl is-enabled --quiet "${UNIT}" 2>/dev/null; then
  check_pass "${UNIT} is enabled for reboot persistence"
else
  check_fail "${UNIT} is not enabled" "Enable the unit so it survives server reboots"
fi

main_pid="$(systemctl show -p MainPID --value "${UNIT}" 2>/dev/null || echo 0)"
if [[ "${main_pid}" =~ ^[1-9][0-9]*$ ]]; then
  proc_user="$(ps -o user= -p "${main_pid}" 2>/dev/null | tr -d '[:space:]' || true)"
  if [[ "${proc_user}" == "ltpulse" ]]; then
    check_pass "Security audit: process (PID ${main_pid}) runs as non-root user 'ltpulse'"
  else
    check_fail "Security audit failed: process runs as '${proc_user:-unknown}' (must be 'ltpulse')" "Switch the service away from root to dedicated user 'ltpulse' and check file access"
  fi
else
  check_fail "No running MainPID for ${UNIT}" "Restore the service process first"
fi

restart_policy="$(systemctl show -p Restart --value "${UNIT}" 2>/dev/null || true)"
if [[ "${restart_policy}" == "on-failure" || "${restart_policy}" == "always" ]]; then
  check_pass "Crash recovery enabled (Restart=${restart_policy})"
else
  check_fail "Crash recovery disabled (Restart=${restart_policy:-no})" "Set Restart=on-failure (or always) in the unit and reload systemd"
fi

http_body="$(curl -sf --max-time 3 http://127.0.0.1:8081/health 2>/dev/null || true)"
if [[ -n "${http_body}" ]] && printf '%s' "${http_body}" | jq -e '.status == "ok" and .env == "production"' >/dev/null 2>&1; then
  check_pass "Health probe 127.0.0.1:8081/health returned HTTP 200 (status=ok, env=production)"
else
  check_fail "Health probe 127.0.0.1:8081/health failed or returned wrong environment" "Check listening sockets with 'sudo ss -tlnp' and inspect ${ENV_FILE}"
fi

world_writable="false"
for f in "${APP_FILE}" "${ENV_FILE}"; do
  if [[ -f "${f}" ]]; then
    perm="$(stat -c '%a' "${f}" 2>/dev/null || echo "000")"
    last_digit="${perm: -1}"
    if (( (last_digit & 2) != 0 )); then
      world_writable="true"
    fi
  fi
done
if [[ -f "${ENV_FILE}" && "${world_writable}" == "false" ]]; then
  check_pass "File permissions hardened (no world-writable app/env files)"
else
  check_fail "Insecure world-writable permissions or missing ${ENV_FILE}" "Check ls -la ${APP_FILE} ${ENV_FILE}"
fi

check_summary "01-systemd-service-ops" "incident"
