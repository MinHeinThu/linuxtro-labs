#!/usr/bin/env bash
# break-built.sh — Stage 3: inject realistic permission, ACL, sticky-bit, and sudo regressions.
set -euo pipefail

RELEASES_DIR="/srv/lt_acl/releases"
DROPBOX_DIR="/srv/lt_acl/dropbox"
RELOAD_SCRIPT="/srv/lt_acl/bin/reload-app.sh"
RELOAD_LOG="/srv/lt_acl/run/last-reload.log"
SUDO_FILE="/etc/sudoers.d/lt-ops-acl"

if [[ ! -d "${RELEASES_DIR}" || ! -d "${DROPBOX_DIR}" || ! -f "${SUDO_FILE}" ]]; then
  printf 'ERROR: Stage 2 build objects not found. Complete Stage 2 Build before running break.\n' >&2
  exit 1
fi

# 1. Strip setgid and default ACLs from /srv/lt_acl/releases (simulates careless chmod/rsync).
chmod 0770 "${RELEASES_DIR}"
setfacl -k "${RELEASES_DIR}"

# 2. Strip sticky bit from /srv/lt_acl/dropbox.
chmod -t "${DROPBOX_DIR}"

# 3. Security regression: world-writable sudo target script.
chmod 0777 "${RELOAD_SCRIPT}"

# 4. Security regression: over-privileged sudoers rule (valid syntax & 0440 so host sudo stays clean).
cat > "${SUDO_FILE}" <<'EOF'
# Temporary debug escalation
lt_ops1 ALL=(root) NOPASSWD: ALL
EOF
chown root:root "${SUDO_FILE}"
chmod 0440 "${SUDO_FILE}"

# 5. Clear reload log so learner must verify live execution after repair.
rm -f -- "${RELOAD_LOG}"
