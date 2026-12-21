#!/usr/bin/env bash
# Stage 2/3 verification: end-state checks for lt-pulse.service build & break recovery.
set -euo pipefail
# shellcheck source=../../../../cli/lib/grading.sh
source "${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh"

UNIT="lt-pulse.service"
APP_FILE="/opt/lt-pulse/server.py"
ENV_FILE="/etc/lt-pulse/pulse.env"

# 1. Dedicated non-login system user
if id -u ltpulse >/dev/null 2>&1; then
  shell_path="$(getent passwd ltpulse | cut -d: -f7)"
  if [[ "${shell_path}" == "/sbin/nologin" || "${shell_path}" == "/usr/sbin/nologin" ]]; then
    check_pass "System user 'ltpulse' exists with non-login shell (${shell_path})"
  else
    check_fail "User 'ltpulse' has interactive shell (${shell_path})" "System service accounts should use /sbin/nologin"
  fi
else
  check_fail "Dedicated system user 'ltpulse' does not exist" "Create a system user with useradd --system --shell /sbin/nologin"
fi

# 2. Service active
if systemctl is-active --quiet "${UNIT}"; then
  check_pass "${UNIT} is active (running)"
else
  check_fail "${UNIT} is not active" "Inspect 'systemctl status ${UNIT}' and 'sudo journalctl -u ${UNIT} -n 20 --no-pager'"
fi

# 3. Service enabled
if systemctl is-enabled --quiet "${UNIT}" 2>/dev/null; then
  check_pass "${UNIT} is enabled for boot survival"
else
  check_fail "${UNIT} is not enabled" "Ensure [Install] WantedBy=multi-user.target is set and enable the unit"
fi

# 4. Security: running as ltpulse (not root)
main_pid="$(systemctl show -p MainPID --value "${UNIT}" 2>/dev/null || echo 0)"
if [[ "${main_pid}" =~ ^[1-9][0-9]*$ ]]; then
  proc_user="$(ps -o user= -p "${main_pid}" 2>/dev/null | tr -d '[:space:]' || true)"
  if [[ "${proc_user}" == "ltpulse" ]]; then
    check_pass "Running process (PID ${main_pid}) executes as non-root user 'ltpulse'"
  else
    check_fail "Running process executes as '${proc_user:-unknown}' (must be 'ltpulse')" "Set User=ltpulse in the unit, reload systemd, and check script permissions"
  fi
else
  check_fail "No running MainPID found for ${UNIT}" "Get the service running first, then verify its process owner"
fi

# 5. Restart policy
restart_policy="$(systemctl show -p Restart --value "${UNIT}" 2>/dev/null || true)"
if [[ "${restart_policy}" == "on-failure" || "${restart_policy}" == "always" ]]; then
  check_pass "Auto-recovery restart policy configured (Restart=${restart_policy})"
else
  check_fail "Restart policy is '${restart_policy:-no}' (expected on-failure or always)" "Configure Restart= in [Service] and run systemctl daemon-reload"
fi

# 6. Live HTTP health endpoint & environment
http_body="$(curl -sf --max-time 3 http://127.0.0.1:8081/health 2>/dev/null || true)"
if [[ -n "${http_body}" ]] && printf '%s' "${http_body}" | jq -e '.status == "ok" and .env == "production"' >/dev/null 2>&1; then
  check_pass "HTTP 200 on 127.0.0.1:8081/health with status=ok and env=production"
else
  check_fail "127.0.0.1:8081/health did not return status=ok & env=production" "Check 'sudo ss -tlnp' and verify PORT=8081 and APP_ENV=production in ${ENV_FILE}"
fi

# 7. Security: no world-writable permissions on app or env file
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
  check_pass "App and environment file permissions are not world-writable"
else
  check_fail "Missing ${ENV_FILE} or insecure world-writable permissions detected" "Verify ${ENV_FILE} exists and remove other-write permissions (chmod o-w)"
fi

check_summary "01-systemd-service-ops" "build"
