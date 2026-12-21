#!/usr/bin/env bash
# Stage 4: Cold Incident — Nginx HTTPS on 8445 broken by SELinux port denial, bad webroot label, and 0644 key.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "${SCRIPT_DIR}/setup-build.sh"

# Generate valid cert/key, then deliberately leave server.key world-readable (0644)
openssl req -x509 -nodes -newkey rsa:2048 \
  -keyout /etc/pki/lt-web/server.key \
  -out /etc/pki/lt-web/server.crt \
  -days 30 -subj "/CN=lt-web.local" >/dev/null 2>&1
restorecon -Rv /etc/pki/lt-web >/dev/null 2>&1 || true
chmod 0644 /etc/pki/lt-web/server.key /etc/pki/lt-web/server.crt

# Valid Nginx HTTPS server block on custom port 8445
cat <<'NGXEOF' > /etc/nginx/conf.d/lt-web.conf
server {
    listen 127.0.0.1:8445 ssl;
    server_name lt-web.local;

    ssl_certificate     /etc/pki/lt-web/server.crt;
    ssl_certificate_key /etc/pki/lt-web/server.key;

    root /srv/lt_web;
    index index.html;

    location / {
        try_files $uri $uri/ =404;
    }
}
NGXEOF

# Ensure SELinux blocks both port 8445 and /srv/lt_web/index.html
semanage port -d -t http_port_t -p tcp 8445 >/dev/null 2>&1 || true
semanage fcontext -d '/srv/lt_web(/.*)?' >/dev/null 2>&1 || true
chcon -t user_tmp_t /srv/lt_web/index.html 2>/dev/null || true

setenforce 1 >/dev/null 2>&1 || true
systemctl disable nginx >/dev/null 2>&1 || true
systemctl restart nginx >/dev/null 2>&1 || true
