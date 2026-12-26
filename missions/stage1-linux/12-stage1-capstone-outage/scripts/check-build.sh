#!/usr/bin/env bash
# check-build.sh — Per-criterion 5-layer grading for 12-stage1-capstone-outage (Build & Break).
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
DATA_MNT="/srv/lt_cap/data"
CATALOG="${DATA_MNT}/release-catalog.json"
API_UNIT="lt-cap-api.service"
NGINX_CONF="/etc/nginx/conf.d/lt-cap.conf"
HC_SCRIPT="/srv/lt_cap/bin/cap-healthcheck.sh"
REPORT="/srv/lt_cap/reports/health-status.txt"

REPORT_BAK=""
if [[ -f "${REPORT}" ]]; then
  REPORT_BAK="$(mktemp /var/tmp/lt_cap_rbak.XXXXXX)"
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

# 1. Host safety & security baseline (SELinux Enforcing, firewalld active, /etc/fstab untouched)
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

# 2. Layer 1: LVM VG/LV active, mounted at /srv/lt_cap/data, & release-catalog.json intact
if lvs vg_ltcap/lv_ltcap_data >/dev/null 2>&1 \
   && mountpoint -q "${DATA_MNT}" 2>/dev/null \
   && findmnt -n -o SOURCE "${DATA_MNT}" 2>/dev/null | grep -Fq "vg_ltcap-lv_ltcap_data" \
   && [[ -f "${CATALOG}" ]] \
   && grep -Fq '"capstone_integrity": "lt-cap-v1-verified"' "${CATALOG}"; then
  check_pass "Layer 1 (LVM): vg_ltcap/lv_ltcap_data active, mounted at ${DATA_MNT}, catalog intact"
else
  check_fail "Layer 1 (LVM): vg_ltcap/lv_ltcap_data active, mounted at ${DATA_MNT}, catalog intact" \
    "Check 'lvs', 'mountpoint ${DATA_MNT}', and confirm ${CATALOG} exists with intact JSON."
fi

# 3. Layer 2: Backend systemd service lt-cap-api.service running as lt_cap_svc & healthy on 127.0.0.1:18080
api_user="$(systemctl show -p User --value "${API_UNIT}" 2>/dev/null || true)"
api_body="$(curl -fsS --max-time 4 http://127.0.0.1:18080/api/catalog 2>/dev/null || true)"
if systemctl is-active --quiet "${API_UNIT}" \
   && systemctl is-enabled --quiet "${API_UNIT}" \
   && [[ "${api_user}" == "lt_cap_svc" ]] \
   && printf '%s' "${api_body}" | grep -Fq "lt-cap-v1-verified"; then
  check_pass "Layer 2 (Systemd): ${API_UNIT} active, enabled, running as lt_cap_svc, HTTP 200 on 127.0.0.1:18080"
else
  check_fail "Layer 2 (Systemd): ${API_UNIT} active, enabled, running as lt_cap_svc, HTTP 200 on 127.0.0.1:18080" \
    "Inspect 'systemctl status ${API_UNIT}', 'journalctl -u ${API_UNIT}', User=lt_cap_svc, and curl 127.0.0.1:18080/api/catalog."
fi

# 4. Layer 3a: SELinux labels & boolean for Nginx on port 8088
se_bool="$(getsebool httpd_can_network_connect 2>/dev/null | awk '{print $NF}' || true)"
www_ctx="$(stat -c '%C' /srv/lt_cap/www/index.html 2>/dev/null || true)"
if semanage port -l 2>/dev/null | grep -Eq '^http_port_t[[:space:]]+tcp[[:space:]].*(^|[^0-9])8088([^0-9]|$)' \
   && [[ "${se_bool}" == "on" ]] \
   && [[ "${www_ctx}" == *httpd_sys_content_t* ]]; then
  check_pass "Layer 3 (SELinux): TCP/8088 http_port_t, httpd_can_network_connect=on, www=httpd_sys_content_t"
else
  check_fail "Layer 3 (SELinux): TCP/8088 http_port_t, httpd_can_network_connect=on, www=httpd_sys_content_t" \
    "Verify 'semanage port -l | grep http_port_t', 'getsebool httpd_can_network_connect' (${se_bool}), and 'ls -Z /srv/lt_cap/www'."
fi

# 5. Layer 3b: Nginx active & serving both static / and proxied /api/catalog on port 8088
root_body="$(curl -fsS --max-time 4 http://127.0.0.1:8088/ 2>/dev/null || true)"
proxy_body="$(curl -fsS --max-time 4 http://127.0.0.1:8088/api/catalog 2>/dev/null || true)"
if [[ -f "${NGINX_CONF}" ]] \
   && nginx -t >/dev/null 2>&1 \
   && systemctl is-active --quiet nginx \
   && printf '%s' "${root_body}" | grep -Fq "Linuxtro Capstone Portal" \
   && printf '%s' "${proxy_body}" | grep -Fq "lt-cap-v1-verified"; then
  check_pass "Layer 3 (Nginx): active on port 8088, static / and proxied /api/catalog return HTTP 200"
else
  check_fail "Layer 3 (Nginx): active on port 8088, static / and proxied /api/catalog return HTTP 200" \
    "Test 'nginx -t', 'curl -i http://127.0.0.1:8088/', 'curl -i http://127.0.0.1:8088/api/catalog', and /var/log/nginx/error.log."
fi

# 6. Layer 4: Firewalld allows 8088/tcp (runtime + permanent) and keeps internal 18080/tcp closed
if firewall-cmd --query-port=8088/tcp >/dev/null 2>&1 \
   && firewall-cmd --permanent --query-port=8088/tcp >/dev/null 2>&1 \
   && ! firewall-cmd --query-port=18080/tcp >/dev/null 2>&1 \
   && ! firewall-cmd --permanent --query-port=18080/tcp >/dev/null 2>&1; then
  check_pass "Layer 4 (Firewalld): 8088/tcp open (runtime + permanent) and internal 18080/tcp stays closed"
else
  check_fail "Layer 4 (Firewalld): 8088/tcp open (runtime + permanent) and internal 18080/tcp stays closed" \
    "Check 'firewall-cmd --list-ports' and '--permanent --list-ports' (allow 8088/tcp only; never expose 18080/tcp)."
fi

# 7. Layer 5a: Healthcheck script syntax, safe permissions, strict mode, & EXIT trap
if [[ -f "${HC_SCRIPT}" ]]; then
  hc_perm="$(octal_perm "${HC_SCRIPT}")"
  active_code="$(grep -v '^[[:space:]]*#' "${HC_SCRIPT}" || true)"
  has_e=0; has_u=0; has_pf=0; has_trap=0
  printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*set([[:space:]]+[^#]*[[:space:]]|[[:space:]]+)(-[a-zA-Z]*e[a-zA-Z]*|-[a-zA-Z]*o[[:space:]]+errexit)([[:space:]]|$)' && has_e=1
  printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*set([[:space:]]+[^#]*[[:space:]]|[[:space:]]+)(-[a-zA-Z]*u[a-zA-Z]*|-[a-zA-Z]*o[[:space:]]+nounset)([[:space:]]|$)' && has_u=1
  printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*set([[:space:]]+[^#]*[[:space:]]|[[:space:]]+)-[a-zA-Z]*o[[:space:]]+pipefail([[:space:]]|$)' && has_pf=1
  printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*trap[[:space:]].*EXIT' && has_trap=1

  if [[ ! -x "${HC_SCRIPT}" ]] || (( (8#${hc_perm} & 8#0002) != 0 )); then
    check_fail "Layer 5 (Ops Script): ${HC_SCRIPT} executable, not world-writable, strict mode + EXIT trap" \
      "Fix permissions on ${HC_SCRIPT} (current mode ${hc_perm}; must be executable and not world-writable, e.g. 0755)."
  elif ! bash -n "${HC_SCRIPT}" 2>/dev/null; then
    check_fail "Layer 5 (Ops Script): ${HC_SCRIPT} executable, not world-writable, strict mode + EXIT trap" \
      "Run 'bash -n ${HC_SCRIPT}' to fix syntax errors."
  elif [[ "${has_e}" -ne 1 || "${has_u}" -ne 1 || "${has_pf}" -ne 1 || "${has_trap}" -ne 1 ]]; then
    check_fail "Layer 5 (Ops Script): ${HC_SCRIPT} executable, not world-writable, strict mode + EXIT trap" \
      "Ensure uncommented 'set -euo pipefail' and 'trap ... EXIT' are active in ${HC_SCRIPT}."
  else
    check_pass "Layer 5 (Ops Script): ${HC_SCRIPT} verified (mode ${hc_perm}, bash -n OK, strict mode + EXIT trap)"
  fi
else
  check_fail "Layer 5 (Ops Script): ${HC_SCRIPT} executable, not world-writable, strict mode + EXIT trap" \
    "Create ${HC_SCRIPT} as specified in the Blueprint."
fi

# 8. Layer 5b: Live health-status.txt report matches actual release-catalog.json SHA-256
expected_hash="$(sha256sum "${CATALOG}" 2>/dev/null | awk '{print $1}' || true)"
if [[ -n "${expected_hash}" && -f "${REPORT}" ]] \
   && grep -Fq "OK" "${REPORT}" \
   && grep -Fq "catalog_sha256=${expected_hash}" "${REPORT}"; then
  check_pass "Layer 5 (Report): ${REPORT} contains verified OK entry with exact catalog_sha256"
else
  check_fail "Layer 5 (Report): ${REPORT} contains verified OK entry with exact catalog_sha256" \
    "Run ${HC_SCRIPT} so ${REPORT} records 'OK catalog_sha256=<sha256>' matching ${CATALOG}."
fi

# 9. Layer 5c: Behavioral negative test — script MUST exit non-zero on unreachable URL & leak zero temp dirs
shopt -s nullglob
if [[ -x "${HC_SCRIPT}" ]]; then
  if "${HC_SCRIPT}" "http://127.0.0.1:19999/api/catalog" >/dev/null 2>&1; then
    check_fail "Layer 5 (Failure Test): ${HC_SCRIPT} exits non-zero on dead endpoint and leaks zero temp dirs" \
      "FALSE GREEN: ${HC_SCRIPT} exited 0 against unreachable port 19999! Ensure \$1 URL override works and remove '|| true'."
  else
    leaks=( /var/tmp/lt_cap_tmp.* )
    if [[ "${#leaks[@]}" -eq 0 ]]; then
      check_pass "Layer 5 (Failure Test): ${HC_SCRIPT} failed loudly on unreachable endpoint and cleaned temp dirs"
    else
      check_fail "Layer 5 (Failure Test): ${HC_SCRIPT} exits non-zero on dead endpoint and leaks zero temp dirs" \
        "Found ${#leaks[@]} leaked /var/tmp/lt_cap_tmp.* dir(s). Verify EXIT trap cleanup."
    fi
  fi
else
  check_fail "Layer 5 (Failure Test): ${HC_SCRIPT} exits non-zero on dead endpoint and leaks zero temp dirs" \
    "Make ${HC_SCRIPT} executable first."
fi

check_summary "${MISSION_ID}" "build"
