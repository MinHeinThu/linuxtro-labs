#!/usr/bin/env bash
# Stage 4 Cold Incident verification for 04-web-tls-selinux.
set -euo pipefail
# shellcheck source=../../../../cli/lib/grading.sh
source "${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh"

selinux_mode="$(getenforce 2>/dev/null || echo Unknown)"
if [[ "${selinux_mode}" == "Enforcing" ]]; then
  check_pass "Security audit: SELinux remains Enforcing"
else
  check_fail "Security audit failed: SELinux is '${selinux_mode}' (must stay Enforcing)" "Re-enable Enforcing mode with 'sudo setenforce 1' and fix policy properly"
fi

if nginx -t >/dev/null 2>&1 && systemctl is-active --quiet nginx && systemctl is-enabled --quiet nginx 2>/dev/null; then
  check_pass "nginx config valid, service is active and enabled"
else
  check_fail "nginx is not active+enabled or config failed syntax test" "Check 'sudo nginx -t' and 'sudo journalctl -u nginx -n 20 --no-pager'"
fi

if semanage port -l 2>/dev/null | grep -E '^http_port_t[[:space:]]+tcp' | grep -qw '8445'; then
  check_pass "SELinux allows tcp/8445 as http_port_t"
else
  check_fail "SELinux blocks tcp/8445 (missing from http_port_t)" "Inspect 'sudo semanage port -l | grep http_port_t'"
fi

file_ctx="$(ls -Z /srv/lt_web/index.html 2>/dev/null || true)"
fctx_saved="$(semanage fcontext -l -C 2>/dev/null || true)"
if [[ "${file_ctx}" == *":httpd_sys_content_t:"* ]] && printf '%s' "${fctx_saved}" | grep -q '/srv/lt_web'; then
  check_pass "/srv/lt_web/index.html carries persistent httpd_sys_content_t label"
else
  check_fail "/srv/lt_web/index.html context incorrect or not persisted with semanage fcontext" "Inspect 'ls -laZ /srv/lt_web/index.html' and persist with semanage fcontext + restorecon"
fi

key_file="/etc/pki/lt-web/server.key"
if [[ -f "${key_file}" ]]; then
  key_perm="$(stat -c '%a' "${key_file}" 2>/dev/null || echo 777)"
  if [[ "${key_perm}" == "600" || "${key_perm}" == "400" ]]; then
    check_pass "TLS private key ${key_file} hardened (mode ${key_perm})"
  else
    check_fail "TLS private key ${key_file} mode is ${key_perm} (must be 600)" "Restrict key permissions with chmod 0600"
  fi
else
  check_fail "TLS private key missing at ${key_file}" "Verify /etc/pki/lt-web/server.key exists"
fi

body="$(curl -skf --max-time 3 https://127.0.0.1:8445/ 2>/dev/null || true)"
if [[ "${body}" == *"LINUXTRO_WEB_OK"* ]]; then
  check_pass "HTTPS probe https://127.0.0.1:8445/ returned HTTP 200 with LINUXTRO_WEB_OK"
else
  check_fail "HTTPS probe https://127.0.0.1:8445/ failed" "Check 'curl -skfv https://127.0.0.1:8445/' and '/var/log/nginx/error.log'"
fi

check_summary "04-web-tls-selinux" "incident"
