#!/usr/bin/env bash
# Stage 2/3 verification for 03-networking-firewall.
set -euo pipefail
# shellcheck source=../../../../cli/lib/grading.sh
source "${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh"

PRIMARY_IP="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1); exit}}' || true)"
if [[ -z "${PRIMARY_IP}" ]]; then
  PRIMARY_IP="$(hostname -I 2>/dev/null | awk '{print $1}' || true)"
fi

# 1. Security: firewalld stays active
if systemctl is-active --quiet firewalld; then
  check_pass "Security check: firewalld.service is active and enforcing"
else
  check_fail "firewalld.service is NOT active" "Never disable firewalld — enable and start firewalld, then open only 8082/tcp"
fi

# 2. Firewalld runtime + permanent allow 8082/tcp (and ssh stays allowed)
rt_ports="$(firewall-cmd --list-ports 2>/dev/null || true)"
perm_ports="$(firewall-cmd --permanent --list-ports 2>/dev/null || true)"
if [[ " ${rt_ports} " == *" 8082/tcp "* && " ${perm_ports} " == *" 8082/tcp "* ]]; then
  check_pass "firewalld allows 8082/tcp in both runtime and permanent rules"
else
  check_fail "8082/tcp missing from runtime or permanent firewalld rules" "Run 'firewall-cmd --permanent --add-port=8082/tcp && firewall-cmd --reload'"
fi

# 3. Service active, enabled, and bound on 0.0.0.0:8082 (not loopback-only)
if systemctl is-active --quiet lt-netapp.service && systemctl is-enabled --quiet lt-netapp.service 2>/dev/null; then
  check_pass "lt-netapp.service is active and enabled"
else
  check_fail "lt-netapp.service is not both active and enabled" "Check 'systemctl status lt-netapp.service' and enable --now"
fi

if ss -tlnH 2>/dev/null | grep -Eq '(0\.0\.0\.0|\*|\[::\]):8082[[:space:]]'; then
  check_pass "Port 8082 is bound on all interfaces (0.0.0.0 / *)"
else
  check_fail "Port 8082 is not listening on 0.0.0.0 (may be loopback-only or down)" "Check 'sudo ss -tlnp | grep 8082' and BIND_HOST in /etc/lt-netapp/netapp.env"
fi

# 4. Name resolution for api.lt-lab.local matches primary IPv4
resolved_ip="$(getent ahostsv4 api.lt-lab.local 2>/dev/null | awk '{print $1; exit}' || true)"
if [[ -n "${PRIMARY_IP}" && "${resolved_ip}" == "${PRIMARY_IP}" ]]; then
  check_pass "api.lt-lab.local resolves to VM primary IPv4 (${PRIMARY_IP})"
else
  check_fail "api.lt-lab.local resolves to '${resolved_ip:-unresolved}' (expected ${PRIMARY_IP:-primary IP})" "Compare 'ip -4 -br addr' with /etc/hosts"
fi

# 5. Live HTTP check via api.lt-lab.local:8082
body="$(curl -sf --max-time 3 http://api.lt-lab.local:8082/health 2>/dev/null || true)"
if [[ -n "${body}" ]] && printf '%s' "${body}" | jq -e '.status == "ok" and .service == "lt-netapp"' >/dev/null 2>&1; then
  check_pass "Live probe http://api.lt-lab.local:8082/health returned HTTP 200 (status=ok)"
else
  check_fail "Live probe http://api.lt-lab.local:8082/health failed" "Test with 'curl -v http://api.lt-lab.local:8082/health'"
fi

check_summary "03-networking-firewall" "build"
