#!/usr/bin/env bash
# Stage 3: Silently break SELinux file context and TLS key permissions on the learner's working Nginx build.
set -euo pipefail

if [[ -f /srv/lt_web/index.html ]]; then
  chcon -t user_tmp_t /srv/lt_web/index.html 2>/dev/null || true
fi

if [[ -f /etc/pki/lt-web/server.key ]]; then
  chmod 0644 /etc/pki/lt-web/server.key
fi

semanage port -d -t http_port_t -p tcp 8445 >/dev/null 2>&1 || true
systemctl restart nginx >/dev/null 2>&1 || true
