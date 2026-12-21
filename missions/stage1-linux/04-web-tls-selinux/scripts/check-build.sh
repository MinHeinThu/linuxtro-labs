#!/usr/bin/env bash
# Stage 2/3 verification for 04-web-tls-selinux.
set -euo pipefail
# shellcheck source=../../../../cli/lib/grading.sh
source "${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh"

# 1. Security: SELinux must remain Enforcing
selinux_mode="$(getenforce 2>/dev/null || echo Unknown)"
if [[ "${selinux_mode}" == "Enforcing" ]]; then
  check_pass "Security audit: SELinux is Enforcing"
else
  check_fail "Security audit failed: SELinux mode is '${selinux_mode}' (must be Enforcing)" "Run 'sudo setenforce 1' and fix the policy instead of disabling SELinux"
fi

# 2. Nginx syntax, active, enabled
if nginx -t >/dev/null 2>&1 && systemctl is-active --quiet nginx && systemctl is-enabled --quiet nginx 2>/dev/null; then
  check_pass "nginx config valid, service is active and enabled"
else
  check_fail "nginx config invalid or nginx.service not active+enabled" "Run 'sudo nginx -t' and 'sudo journalctl -u nginx -n 20 --no-pager'"
fi

# 3. SELinux port 8445 labeled http_port_t
if semanage port -l 2>/dev/null | grep -E '^http_port_t[[:space:]]+tcp' | grep -qw '8445'; then
  check_pass "SELinux policy allows tcp/8445 as http_port_t"
else
  check_fail "TCP port 8445 is not labeled http_port_t in SELinux" "Run 'sudo semanage port -a -t http_port_t -p tcp 8445'"
fi

# 4. SELinux persistent file context on /srv/lt_web/index.html
file_ctx="$(ls -Z /srv/lt_web/index.html 2>/dev/null || true)"
fctx_saved="$(semanage fcontext -l -C 2>/dev/null || true)"
if [[ "${file_ctx}" == *":httpd_sys_content_t:"* ]] && printf '%s' "${fctx_saved}" | grep -q '/srv/lt_web'; then
  check_pass "/srv/lt_web/index.html has persistent httpd_sys_content_t label"
else
  check_fail "/srv/lt_web/index.html missing httpd_sys_content_t or not persisted via semanage fcontext" "Use 'semanage fcontext -a -t httpd_sys_content_t \"/srv/lt_web(/.*)?\"' and 'restorecon -Rv /srv/lt_web'"
fi

# 5. TLS private key hardened (no group/other access)
key_file="/etc/pki/lt-web/server.key"
if [[ -f "${key_file}" ]]; then
  key_perm="$(stat -c '%a' "${key_file}" 2>/dev/null || echo 777)"
  if [[ "${key_perm}" == "600" || "${key_perm}" == "400" ]]; then
    check_pass "TLS private key ${key_file} hardened (mode ${key_perm})"
  else
    check_fail "TLS private key ${key_file} permissions too open (mode ${key_perm}, expected 600)" "Run 'sudo chmod 0600 ${key_file}'"
  fi
else
  check_fail "TLS private key missing at ${key_file}" "Generate self-signed cert/key with openssl under /etc/pki/lt-web/"
fi

# 6. Live HTTPS response on port 8445
body="$(curl -skf --max-time 3 https://127.0.0.1:8445/ 2>/dev/null || true)"
if [[ "${body}" == *"LINUXTRO_WEB_OK"* ]]; then
  check_pass "HTTPS probe https://127.0.0.1:8445/ returned HTTP 200 with LINUXTRO_WEB_OK"
else
  check_fail "HTTPS probe https://127.0.0.1:8445/ failed or missing LINUXTRO_WEB_OK" "Test with 'curl -skfv https://127.0.0.1:8445/' and check /var/log/nginx/error.log"
fi

check_summary "04-web-tls-selinux" "build"
