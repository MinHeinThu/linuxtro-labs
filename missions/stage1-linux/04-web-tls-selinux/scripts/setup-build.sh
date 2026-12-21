#!/usr/bin/env bash
# Stage 2 setup for 04-web-tls-selinux.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "${SCRIPT_DIR}/clean.sh" >/dev/null 2>&1 || true

if ! command -v openssl >/dev/null 2>&1; then
  dnf install -y -q openssl >/dev/null 2>&1 || true
fi

install -d -m 0755 /srv/lt_web /etc/pki/lt-web
cat <<'HTMLEOF' > /srv/lt_web/index.html
<!doctype html>
<html><body><h1>LINUXTRO_WEB_OK</h1></body></html>
HTMLEOF
chmod 0644 /srv/lt_web/index.html
# Intentionally leave an incompatible SELinux context so learner practices semanage fcontext + restorecon
chcon -t user_tmp_t /srv/lt_web/index.html 2>/dev/null || true
