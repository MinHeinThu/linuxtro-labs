#!/usr/bin/env bash
# Stage 4 Cold Incident verification for 03-networking-firewall.
set -euo pipefail
# shellcheck source=../../../../cli/lib/grading.sh
source "${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh"

PRIMARY_IP="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1); exit}}' || true)"
if [[ -z "${PRIMARY_IP}" ]]; then
  PRIMARY_IP="$(hostname -I 2>/dev/null | awk '{print $1}' || true)"
fi

if systemctl is-active --quiet firewalld; then
  check_pass "Security audit: firewalld.service is active and enforcing"
else
  check_fail "Security audit failed: firewalld.service is stopped" "Start firewalld and configure port 8082/tcp properly"
fi

rt_ports="$(firewall-cmd --list-ports 2>/dev/null || true)"
perm_ports="$(firewall-cmd --permanent --list-ports 2>/dev/null || true)"
if [[ " ${rt_ports} " == *" 8082/tcp "* && " ${perm_ports} " == *" 8082/tcp "* ]]; then
  check_pass "firewalld allows 8082/tcp in both runtime and permanent config"
else
  check_fail "8082/tcp not allowed persistently in firewalld" "Use firewall-cmd --permanent --add-port=8082/tcp and --reload"
fi

if systemctl is-active --quiet lt-netapp.service && systemctl is-enabled --quiet lt-netapp.service 2>/dev/null; then
  check_pass "lt-netapp.service is active and enabled"
else
  check_fail "lt-netapp.service is not active and enabled" "Check systemctl status lt-netapp.service"
fi

if ss -tlnH 2>/dev/null | grep -Eq '(0\.0\.0\.0|\*|\[::\]):8082[[:space:]]'; then
  check_pass "Socket bound on all interfaces (0.0.0.0:8082)"
else
  check_fail "Port 8082 is still loopback-only or not listening" "Inspect 'sudo ss -tlnp | grep 8082' and /etc/lt-netapp/netapp.env"
fi

resolved_ip="$(getent ahostsv4 api.lt-lab.local 2>/dev/null | awk '{print $1; exit}' || true)"
if [[ -n "${PRIMARY_IP}" && "${resolved_ip}" == "${PRIMARY_IP}" ]]; then
  check_pass "api.lt-lab.local resolves to VM primary IPv4 (${PRIMARY_IP})"
else
  check_fail "api.lt-lab.local resolves to '${resolved_ip:-unresolved}' (expected ${PRIMARY_IP:-primary IP})" "Check /etc/hosts against 'ip -4 -br addr'"
fi

body="$(curl -sf --max-time 3 http://api.lt-lab.local:8082/health 2>/dev/null || true)"
if [[ -n "${body}" ]] && printf '%s' "${body}" | jq -e '.status == "ok" and .service == "lt-netapp"' >/dev/null 2>&1; then
  check_pass "End-to-end probe http://api.lt-lab.local:8082/health returned HTTP 200"
else
  check_fail "End-to-end probe http://api.lt-lab.local:8082/health failed" "Run 'curl -v http://api.lt-lab.local:8082/health' to see where it fails"
fi

check_summary "03-networking-firewall" "incident"
