#!/usr/bin/env bash
# Clean teardown for 04-web-tls-selinux — removes ONLY lt-web nginx/PKI/SELinux artifacts.
set -euo pipefail

rm -f /etc/nginx/conf.d/lt-web.conf
systemctl stop nginx >/dev/null 2>&1 || true
systemctl disable nginx >/dev/null 2>&1 || true

semanage port -d -t http_port_t -p tcp 8445 >/dev/null 2>&1 || true
semanage fcontext -d '/srv/lt_web(/.*)?' >/dev/null 2>&1 || true

rm -rf /srv/lt_web /etc/pki/lt-web
setenforce 1 >/dev/null 2>&1 || true
