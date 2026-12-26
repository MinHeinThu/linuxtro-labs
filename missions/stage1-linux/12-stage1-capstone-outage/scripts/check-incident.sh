#!/usr/bin/env bash
# check-incident.sh — Per-criterion 5-layer Boss Fight grading for 12-stage1-capstone-outage (Stage 4 Incident).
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

MISSION_ID="12-stage1-capstone-outage"
DATA_MNT="/srv/lt_cap_inc/data"
CATALOG="${DATA_MNT}/release-catalog.json"
API_UNIT="lt-cap-inc-api.service"
NGINX_CONF="/etc/nginx/conf.d/lt-cap-inc.conf"
HC_SCRIPT="/srv/lt_cap_inc/bin/inc-healthcheck.sh"
REPORT="/srv/lt_cap_inc/reports/health-status.txt"

REPORT_BAK=""
if [[ -f "${REPORT}" ]]; then
  REPORT_BAK="$(mktemp /var/tmp/lt_cap_inc_rbak.XXXXXX)"
  cp -p -- "${REPORT}" "${REPORT_BAK}"
fi

cleanup_check() {
  if [[ -n "${REPORT_BAK}" && -f "${REPORT_BAK}" ]]; then
    cp -p -- "${REPORT_BAK}" "${REPORT}" 2>/dev/null || true
    rm -f -- "${REPORT_BAK}" 2>/dev/null || true
  fi
}
trap cleanup_check EXIT

octal_perm() {
  stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1" 2>/dev/null || echo ""
}

# 1. Host safety & security baseline
selinux_mode="$(getenforce 2>/dev/null || echo unknown)"
if [[ "${selinux_mode}" != "Enforcing" ]]; then
  check_fail "Security baseline: SELinux Enforcing, firewalld active, /etc/fstab untouched" \
    "SECURITY FAIL: SELinux is '${selinux_mode}' (must remain Enforcing)."
elif ! systemctl is-active --quiet firewalld 2>/dev/null; then
  check_fail "Security baseline: SELinux Enforcing, firewalld active, /etc/fstab untouched" \
    "SECURITY FAIL: firewalld.service must stay active."
elif grep -Fq "lt_cap" /etc/fstab 2>/dev/null; then
  check_fail "Security baseline: SELinux Enforcing, firewalld active, /etc/fstab untouched" \
    "SAFETY FAIL: Remove lt_cap entries from /etc/fstab."
else
  check_pass "Security baseline verified (SELinux Enforcing, firewalld active, /etc/fstab untouched)"
fi

# 2. Layer 1: LVM vg_ltcap_inc/lv_ltcap_inc active, mounted at /srv/lt_cap_inc/data, & catalog intact
if lvs vg_ltcap_inc/lv_ltcap_inc >/dev/null 2>&1 \
   && mountpoint -q "${DATA_MNT}" 2>/dev/null \
   && findmnt -n -o SOURCE "${DATA_MNT}" 2>/dev/null | grep -Fq "vg_ltcap_inc-lv_ltcap_inc" \
   && [[ -f "${CATALOG}" ]] \
   && grep -Fq '"capstone_integrity": "lt-cap-inc-v2-verified"' "${CATALOG}"; then
  check_pass "Layer 1 (LVM): vg_ltcap_inc/lv_ltcap_inc active, mounted at ${DATA_MNT}, catalog intact"
else
  check_fail "Layer 1 (LVM): vg_ltcap_inc/lv_ltcap_inc active, mounted at ${DATA_MNT}, catalog intact" \
    "Check 'lvs' (is vg_ltcap_inc active?), mount /dev/vg_ltcap_inc/lv_ltcap_inc at ${DATA_MNT}, and verify ${CATALOG}."
fi

# 3. Layer 2: Backend systemd service lt-cap-inc-api.service running as lt_cap_inc_svc & HTTP 200 on 127.0.0.1:18081
api_user="$(systemctl show -p User --value "${API_UNIT}" 2>/dev/null || true)"
api_body="$(curl -fsS --max-time 4 http://127.0.0.1:18081/api/catalog 2>/dev/null || true)"
if systemctl is-active --quiet "${API_UNIT}" \
   && systemctl is-enabled --quiet "${API_UNIT}" \
   && [[ "${api_user}" == "lt_cap_inc_svc" ]] \
   && printf '%s' "${api_body}" | grep -Fq "lt-cap-inc-v2-verified"; then
  check_pass "Layer 2 (Systemd): ${API_UNIT} active, enabled, running as lt_cap_inc_svc, HTTP 200 on 127.0.0.1:18081"
else
  check_fail "Layer 2 (Systemd): ${API_UNIT} active, enabled, running as lt_cap_inc_svc, HTTP 200 on 127.0.0.1:18081" \
    "Inspect 'systemctl cat ${API_UNIT}', 'journalctl -u ${API_UNIT}', and permissions on /srv/lt_cap_inc/bin/cap-inc-api.py."
fi

# 4. Layer 3a: SELinux port 8089, boolean httpd_can_network_connect, & static file context
se_bool="$(getsebool httpd_can_network_connect 2>/dev/null | awk '{print $NF}' || true)"
www_ctx="$(stat -c '%C' /srv/lt_cap_inc/www/index.html 2>/dev/null || true)"
if semanage port -l 2>/dev/null | grep -Eq '^http_port_t[[:space:]]+tcp[[:space:]].*(^|[^0-9])8089([^0-9]|$)' \
   && [[ "${se_bool}" == "on" ]] \
   && [[ "${www_ctx}" == *httpd_sys_content_t* ]]; then
  check_pass "Layer 3 (SELinux): TCP/8089 http_port_t, httpd_can_network_connect=on, www=httpd_sys_content_t"
else
  check_fail "Layer 3 (SELinux): TCP/8089 http_port_t, httpd_can_network_connect=on, www=httpd_sys_content_t" \
    "Check TCP/8089 in 'semanage port -l', 'getsebool httpd_can_network_connect' (${se_bool}), and 'ls -Z /srv/lt_cap_inc/www'."
fi

# 5. Layer 3b: Nginx active & serving static / and proxied /api/catalog on port 8089
root_body="$(curl -fsS --max-time 4 http://127.0.0.1:8089/ 2>/dev/null || true)"
proxy_body="$(curl -fsS --max-time 4 http://127.0.0.1:8089/api/catalog 2>/dev/null || true)"
if [[ -f "${NGINX_CONF}" ]] \
   && nginx -t >/dev/null 2>&1 \
   && systemctl is-active --quiet nginx \
   && printf '%s' "${root_body}" | grep -Fq "Linuxtro Capstone Incident Portal" \
   && printf '%s' "${proxy_body}" | grep -Fq "lt-cap-inc-v2-verified"; then
  check_pass "Layer 3 (Nginx): active on port 8089, static / and proxied /api/catalog return HTTP 200"
else
  check_fail "Layer 3 (Nginx): active on port 8089, static / and proxied /api/catalog return HTTP 200" \
    "Check ${NGINX_CONF} upstream port, 'nginx -t', 'curl -i http://127.0.0.1:8089/', and /var/log/nginx/error.log."
fi

# 6. Layer 4: Firewalld allows 8089/tcp (runtime + permanent) and closed leaked internal 18081/tcp
if firewall-cmd --query-port=8089/tcp >/dev/null 2>&1 \
   && firewall-cmd --permanent --query-port=8089/tcp >/dev/null 2>&1 \
   && ! firewall-cmd --query-port=18081/tcp >/dev/null 2>&1 \
   && ! firewall-cmd --permanent --query-port=18081/tcp >/dev/null 2>&1; then
  check_pass "Layer 4 (Firewalld): 8089/tcp open (runtime + permanent) and leaked internal 18081/tcp closed"
else
  check_fail "Layer 4 (Firewalld): 8089/tcp open (runtime + permanent) and leaked internal 18081/tcp closed" \
    "Inspect 'firewall-cmd --list-ports' and '--permanent --list-ports' (allow 8089/tcp; remove 18081/tcp)."
fi

# 7. Layer 5a: Healthcheck script security, syntax, strict mode, & EXIT trap
if [[ -f "${HC_SCRIPT}" ]]; then
  hc_perm="$(octal_perm "${HC_SCRIPT}")"
  active_code="$(grep -v '^[[:space:]]*#' "${HC_SCRIPT}" || true)"
  has_e=0; has_u=0; has_pf=0; has_trap=0
  printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*set([[:space:]]+[^#]*[[:space:]]|[[:space:]]+)(-[a-zA-Z]*e[a-zA-Z]*|-[a-zA-Z]*o[[:space:]]+errexit)([[:space:]]|$)' && has_e=1
  printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*set([[:space:]]+[^#]*[[:space:]]|[[:space:]]+)(-[a-zA-Z]*u[a-zA-Z]*|-[a-zA-Z]*o[[:space:]]+nounset)([[:space:]]|$)' && has_u=1
  printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*set([[:space:]]+[^#]*[[:space:]]|[[:space:]]+)-[a-zA-Z]*o[[:space:]]+pipefail([[:space:]]|$)' && has_pf=1
  printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*trap[[:space:]].*EXIT' && has_trap=1

  if [[ ! -x "${HC_SCRIPT}" ]] || (( (8#${hc_perm} & 8#0002) != 0 )); then
    check_fail "Layer 5 (Ops Script): ${HC_SCRIPT} safe permissions, bash -n, strict mode + EXIT trap" \
      "SECURITY FAIL: ${HC_SCRIPT} mode is ${hc_perm} (must be executable and not world-writable, e.g. 0755)."
  elif ! bash -n "${HC_SCRIPT}" 2>/dev/null; then
    check_fail "Layer 5 (Ops Script): ${HC_SCRIPT} safe permissions, bash -n, strict mode + EXIT trap" \
      "Run 'bash -n ${HC_SCRIPT}' to fix syntax errors."
  elif [[ "${has_e}" -ne 1 || "${has_u}" -ne 1 || "${has_pf}" -ne 1 || "${has_trap}" -ne 1 ]]; then
    check_fail "Layer 5 (Ops Script): ${HC_SCRIPT} safe permissions, bash -n, strict mode + EXIT trap" \
      "Enable uncommented 'set -euo pipefail' and 'trap ... EXIT' in ${HC_SCRIPT}."
  else
    check_pass "Layer 5 (Ops Script): ${HC_SCRIPT} verified (mode ${hc_perm}, bash -n OK, strict mode + EXIT trap)"
  fi
else
  check_fail "Layer 5 (Ops Script): ${HC_SCRIPT} safe permissions, bash -n, strict mode + EXIT trap" \
    "Script ${HC_SCRIPT} is missing."
fi

# 8. Layer 5b: Live health-status.txt matches real release-catalog.json SHA-256 (not fakehash0000!)
expected_hash="$(sha256sum "${CATALOG}" 2>/dev/null | awk '{print $1}' || true)"
if [[ -n "${expected_hash}" && -f "${REPORT}" ]] \
   && grep -Fq "OK" "${REPORT}" \
   && grep -Fq "catalog_sha256=${expected_hash}" "${REPORT}"; then
  check_pass "Layer 5 (Report): ${REPORT} contains verified OK entry with exact catalog_sha256"
else
  check_fail "Layer 5 (Report): ${REPORT} contains verified OK entry with exact catalog_sha256" \
    "Fix and run ${HC_SCRIPT} so ${REPORT} contains the real SHA-256 of ${CATALOG}."
fi

# 9. Layer 5c: Zero stale/leaked temp dirs + failure test against unreachable port 19999
shopt -s nullglob
pre_leaks=( /var/tmp/lt_cap_inc_tmp.* )
if [[ "${#pre_leaks[@]}" -ne 0 ]]; then
  check_fail "Layer 5 (Failure & Cleanup): no leaked temp dirs and non-zero exit on dead URL" \
    "Found ${#pre_leaks[@]} leftover /var/tmp/lt_cap_inc_tmp.* dir(s). Clean stale leftovers and verify EXIT trap."
elif [[ ! -x "${HC_SCRIPT}" ]]; then
  check_fail "Layer 5 (Failure & Cleanup): no leaked temp dirs and non-zero exit on dead URL" \
    "Make ${HC_SCRIPT} executable first."
elif "${HC_SCRIPT}" "http://127.0.0.1:19999/api/catalog" >/dev/null 2>&1; then
  check_fail "Layer 5 (Failure & Cleanup): no leaked temp dirs and non-zero exit on dead URL" \
    "FALSE GREEN: ${HC_SCRIPT} exited 0 against unreachable port 19999! Remove '|| true' and use curl -fsS."
else
  post_leaks=( /var/tmp/lt_cap_inc_tmp.* )
  if [[ "${#post_leaks[@]}" -eq 0 ]]; then
    check_pass "Layer 5 (Failure & Cleanup): exits non-zero on dead URL with zero /var/tmp/lt_cap_inc_tmp.* leaks"
  else
    check_fail "Layer 5 (Failure & Cleanup): no leaked temp dirs and non-zero exit on dead URL" \
      "Failing run leaked ${#post_leaks[@]} /var/tmp/lt_cap_inc_tmp.* dir(s). Fix your EXIT trap."
  fi
fi

check_summary "${MISSION_ID}" "incident"
