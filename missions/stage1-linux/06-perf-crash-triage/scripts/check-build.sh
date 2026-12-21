#!/usr/bin/env bash
# Stage 2/3 verification for 06-perf-crash-triage.
set -euo pipefail
# shellcheck source=../../../../cli/lib/grading.sh
source "${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh"

UNIT="lt-worker.service"

# 1. Service active & enabled
if systemctl is-active --quiet "${UNIT}" && systemctl is-enabled --quiet "${UNIT}" 2>/dev/null; then
  check_pass "${UNIT} is active (running) and enabled"
else
  check_fail "${UNIT} is not active and enabled" "Check 'systemctl status ${UNIT}' and 'sudo journalctl -u ${UNIT} -n 25 --no-pager'"
fi

# 2. MemoryMax finite and between 64 MiB and 256 MiB
mem_max="$(systemctl show -p MemoryMax --value "${UNIT}" 2>/dev/null || echo infinity)"
if [[ "${mem_max}" =~ ^[0-9]+$ ]] && (( mem_max >= 67108864 && mem_max <= 268435456 )); then
  check_pass "cgroup MemoryMax enforced safely ($((mem_max / 1048576)) MiB, within 64–256 MiB)"
else
  check_fail "MemoryMax is '${mem_max}' (expected finite limit between 64M and 256M)" "Set MemoryMax=128M in [Service] and run systemctl daemon-reload"
fi

# 3. CPUQuota set and <= 50% (<= 500ms per sec)
cpu_quota="$(systemctl show -p CPUQuotaPerSecUSec --value "${UNIT}" 2>/dev/null || echo infinity)"
cpu_ok="$(python3 - "${cpu_quota}" <<'PYEOF'
import re, sys
val = sys.argv[1].strip()
if not val or val == "infinity":
    print("0"); sys.exit(0)
m = re.fullmatch(r"([0-9.]+)(us|ms|s)", val)
if not m:
    print("0"); sys.exit(0)
num, unit = float(m.group(1)), m.group(2)
ms = num / 1000.0 if unit == "us" else (num if unit == "ms" else num * 1000.0)
print("1" if 0 < ms <= 500.0 else "0")
PYEOF
)"
if [[ "${cpu_ok}" == "1" ]]; then
  check_pass "cgroup CPUQuota enforced (${cpu_quota}, <= 50%)"
else
  check_fail "CPUQuota is '${cpu_quota}' (must be finite and <= 50%)" "Set CPUQuota=40% in [Service] and reload systemd"
fi

# 4. TasksMax set and <= 128
tasks_max="$(systemctl show -p TasksMax --value "${UNIT}" 2>/dev/null || echo infinity)"
if [[ "${tasks_max}" =~ ^[0-9]+$ ]] && (( tasks_max >= 1 && tasks_max <= 128 )); then
  check_pass "cgroup TasksMax enforced (${tasks_max}, <= 128)"
else
  check_fail "TasksMax is '${tasks_max}' (must be finite and <= 128)" "Set TasksMax=64 in [Service] and reload systemd"
fi

# 5. Metrics endpoint + heartbeat file
body="$(curl -sf --max-time 3 http://127.0.0.1:8086/metrics 2>/dev/null || true)"
if [[ -n "${body}" ]] && printf '%s' "${body}" | jq -e '.status == "ok" and .mode == "steady"' >/dev/null 2>&1; then
  check_pass "Metrics endpoint 127.0.0.1:8086/metrics returned status=ok, mode=steady"
else
  check_fail "Metrics endpoint 127.0.0.1:8086/metrics failed" "Check /etc/lt-worker/worker.conf (WORKER_MODE=steady) and journalctl -u ${UNIT}"
fi

if [[ -s /var/tmp/lt_worker/heartbeat ]]; then
  check_pass "Worker heartbeat file /var/tmp/lt_worker/heartbeat is active"
else
  check_fail "Missing or empty /var/tmp/lt_worker/heartbeat" "Ensure /var/tmp/lt_worker directory exists and service runs cleanly"
fi

check_summary "06-perf-crash-triage" "build"
