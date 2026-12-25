#!/usr/bin/env bash
# setup-incident.sh — Stage 4 Cold Incident setup for 09-users-sudo-acls.
set -euo pipefail

INC_DIR="/srv/lt_acl_inc"
DEPLOY_DIR="${INC_DIR}/deploy-stage"
INTAKE_DIR="${INC_DIR}/shared-intake"
BIN_DIR="${INC_DIR}/bin"
RUN_DIR="${INC_DIR}/run"
PROMOTE_SCRIPT="${BIN_DIR}/promote-release.sh"
SUDO_FILE="/etc/sudoers.d/lt-inc-deploy"

if ! command -v setfacl >/dev/null 2>&1 || ! command -v getfacl >/dev/null 2>&1; then
  echo "ERROR: 'acl' tools (setfacl/getfacl) are not installed. Run: sudo dnf install -y acl" >&2
  exit 1
fi

# Clean previous Stage 4 incident objects only (mission-scoped).
rm -f -- "${SUDO_FILE}"
rm -rf "${INC_DIR}"

for u in lt_inc_dev1 lt_inc_dev2 lt_inc_audit lt_inc_ops; do
  if id "${u}" >/dev/null 2>&1; then
    userdel "${u}" 2>/dev/null || true
  fi
done
for g in lt_inc_devs lt_inc_ops lt_inc_dev1 lt_inc_dev2 lt_inc_audit lt_inc_ops; do
  if getent group "${g}" >/dev/null 2>&1; then
    groupdel "${g}" 2>/dev/null || true
  fi
done

# Provision isolated incident teams.
groupadd lt_inc_devs
groupadd lt_inc_ops
useradd -M -d "${INC_DIR}" -s /bin/bash -G lt_inc_devs lt_inc_dev1
useradd -M -d "${INC_DIR}" -s /bin/bash -G lt_inc_devs lt_inc_dev2
useradd -M -d "${INC_DIR}" -s /bin/bash lt_inc_audit
useradd -M -d "${INC_DIR}" -s /bin/bash -G lt_inc_ops lt_inc_ops

mkdir -p "${DEPLOY_DIR}" "${INTAKE_DIR}" "${BIN_DIR}" "${RUN_DIR}"
chown root:root "${INC_DIR}" "${BIN_DIR}" "${RUN_DIR}"
chmod 0755 "${INC_DIR}" "${BIN_DIR}" "${RUN_DIR}"

# Defect 1: ACLs were configured, then a careless 'chmod 0700' stripped setgid AND set mask::--- (#effective:---)!
chown root:lt_inc_devs "${DEPLOY_DIR}"
setfacl -m g:lt_inc_devs:rwx,u:lt_inc_audit:rx,d:g:lt_inc_devs:rwx,d:u:lt_inc_audit:rx,d:o::--- "${DEPLOY_DIR}"
chmod 0700 "${DEPLOY_DIR}"

cat > "${DEPLOY_DIR}/release-notes.txt" <<'EOF'
Release v2.4.1 — production rollout notes
EOF
chown lt_inc_dev1:lt_inc_dev1 "${DEPLOY_DIR}/release-notes.txt"
chmod 0600 "${DEPLOY_DIR}/release-notes.txt"

# Defect 2: Shared intake is 0777 without sticky bit or setgid!
chown root:lt_inc_devs "${INTAKE_DIR}"
chmod 0777 "${INTAKE_DIR}"
printf 'signed-build-sha256=9f86d081884c7d659a2feaa0c55ad015\n' > "${INTAKE_DIR}/dev1-artifact.txt"
chown lt_inc_dev1:lt_inc_devs "${INTAKE_DIR}/dev1-artifact.txt"
chmod 0640 "${INTAKE_DIR}/dev1-artifact.txt"

# Defect 3: Root-executed sudo target script is owned by lt_inc_ops and world-writable (0777)!
cat > "${PROMOTE_SCRIPT}" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
mkdir -p /srv/lt_acl_inc/run
printf '%s PROMOTED by=%s uid=%s\n' \
  "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${SUDO_USER:-direct}" "$(id -u)" \
  >> /srv/lt_acl_inc/run/promote.log
echo "Release promoted."
EOF
chown lt_inc_ops:lt_inc_devs "${PROMOTE_SCRIPT}"
chmod 0777 "${PROMOTE_SCRIPT}"

# Defect 4: Sudoers drop-in has a misspelled script path AND a leftover /usr/bin/bash shell escape!
cat > "${SUDO_FILE}" <<'EOF'
# Emergency weekend hotfix - deploy operator
lt_inc_ops ALL=(root) NOPASSWD: /srv/lt_acl_inc/bin/promote-relase.sh, /usr/bin/bash
EOF
chown root:root "${SUDO_FILE}"
chmod 0440 "${SUDO_FILE}"

printf 'Incident environment ready at %s\n' "${INC_DIR}"
