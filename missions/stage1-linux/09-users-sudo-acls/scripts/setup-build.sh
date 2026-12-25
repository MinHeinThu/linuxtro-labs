#!/usr/bin/env bash
# setup-build.sh — Stage 2 workspace setup for 09-users-sudo-acls.
set -euo pipefail

BASE_DIR="/srv/lt_acl"
BIN_DIR="${BASE_DIR}/bin"
RUN_DIR="${BASE_DIR}/run"
RELOAD_SCRIPT="${BIN_DIR}/reload-app.sh"
SUDO_FILE="/etc/sudoers.d/lt-ops-acl"

if ! command -v setfacl >/dev/null 2>&1 || ! command -v getfacl >/dev/null 2>&1; then
  echo "ERROR: 'acl' tools (setfacl/getfacl) are not installed. Run: sudo dnf install -y acl" >&2
  exit 1
fi

# Clean previous Stage 2 state cleanly (mission-scoped users, groups, sudoers, dirs only).
rm -f -- "${SUDO_FILE}"
rm -rf "${BASE_DIR}"

for u in lt_dev1 lt_dev2 lt_auditor lt_ops1; do
  if id "${u}" >/dev/null 2>&1; then
    userdel "${u}" 2>/dev/null || true
  fi
done
for g in lt_devs lt_ops lt_dev1 lt_dev2 lt_auditor lt_ops1; do
  if getent group "${g}" >/dev/null 2>&1; then
    groupdel "${g}" 2>/dev/null || true
  fi
done

mkdir -p "${BIN_DIR}" "${RUN_DIR}"

cat > "${RELOAD_SCRIPT}" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
mkdir -p /srv/lt_acl/run
printf '%s RELOAD by=%s uid=%s\n' \
  "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${SUDO_USER:-direct}" "$(id -u)" \
  >> /srv/lt_acl/run/last-reload.log
echo "Application configuration reloaded."
EOF

chown root:root "${BASE_DIR}" "${BIN_DIR}" "${RUN_DIR}" "${RELOAD_SCRIPT}"
chmod 0755 "${BASE_DIR}" "${BIN_DIR}" "${RUN_DIR}" "${RELOAD_SCRIPT}"

printf 'Workspace ready at %s\n' "${BASE_DIR}"
