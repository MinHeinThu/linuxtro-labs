#!/usr/bin/env bash
# setup-build.sh — Stage 2 isolated secondary sshd lab setup for 10-ssh-hardening-audit.
# NEVER touches host /etc/ssh/sshd_config or host sshd.service on port 22.
set -euo pipefail

LAB_SSH_DIR="/etc/ssh/lt-sshd-lab"
LAB_KEYS_DIR="/srv/lt_ssh_lab/keys"
UNIT_FILE="/etc/systemd/system/lt-sshd-lab.service"

# Clean previous Stage 2 state cleanly (mission-scoped only).
systemctl disable --now lt-sshd-lab.service >/dev/null 2>&1 || true
rm -f -- "${UNIT_FILE}" /run/lt-sshd-lab.pid
systemctl daemon-reload
systemctl reset-failed lt-sshd-lab.service >/dev/null 2>&1 || true

rm -rf "${LAB_SSH_DIR}" /srv/lt_ssh_lab

if command -v semanage >/dev/null 2>&1; then
  if semanage port -l -C 2>/dev/null | grep -Eq 'ssh_port_t.*2222'; then
    semanage port -d -t ssh_port_t -p tcp 2222 2>/dev/null || true
  fi
fi

for u in lt_ssh_admin lt_ssh_blocked; do
  if id "${u}" >/dev/null 2>&1; then
    userdel -r "${u}" 2>/dev/null || true
  fi
  if getent group "${u}" >/dev/null 2>&1; then
    groupdel "${u}" 2>/dev/null || true
  fi
done

# Create isolated lab users unlocked for key-only auth ('*' in shadow: no password login, key auth allowed).
useradd -m -s /bin/bash lt_ssh_admin
usermod -p '*' lt_ssh_admin

useradd -m -s /bin/bash lt_ssh_blocked
usermod -p '*' lt_ssh_blocked

# Prepare isolated sshd directory and host key (inherits /etc/ssh SELinux label).
install -d -m 0755 -o root -g root "${LAB_SSH_DIR}"
ssh-keygen -q -t ed25519 -N "" -f "${LAB_SSH_DIR}/ssh_host_ed25519_key"
chown root:root "${LAB_SSH_DIR}/ssh_host_ed25519_key" "${LAB_SSH_DIR}/ssh_host_ed25519_key.pub"
chmod 0600 "${LAB_SSH_DIR}/ssh_host_ed25519_key"
chmod 0644 "${LAB_SSH_DIR}/ssh_host_ed25519_key.pub"

# Prepare client key storage and pre-install a valid key for lt_ssh_blocked (for negative AllowUsers verification).
install -d -m 0700 -o root -g root "${LAB_KEYS_DIR}"
ssh-keygen -q -t ed25519 -N "" -f "${LAB_KEYS_DIR}/lt_ssh_blocked_ed25519"
chmod 0600 "${LAB_KEYS_DIR}/lt_ssh_blocked_ed25519"
install -d -m 0700 -o lt_ssh_blocked -g lt_ssh_blocked /home/lt_ssh_blocked/.ssh
install -m 0600 -o lt_ssh_blocked -g lt_ssh_blocked \
  "${LAB_KEYS_DIR}/lt_ssh_blocked_ed25519.pub" /home/lt_ssh_blocked/.ssh/authorized_keys

if command -v restorecon >/dev/null 2>&1; then
  restorecon -RF "${LAB_SSH_DIR}" /home/lt_ssh_blocked/.ssh 2>/dev/null || true
fi

printf 'Isolated SSH lab workspace ready at %s and %s (host port 22 untouched).\n' "${LAB_SSH_DIR}" "${LAB_KEYS_DIR}"
