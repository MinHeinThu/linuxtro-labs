#!/usr/bin/env bash
# break-built.sh — Stage 3: inject realistic SSH hardening & permission regressions into lt-sshd-lab.
# NEVER touches host port 22 or /etc/ssh/sshd_config.
set -euo pipefail

CFG="/etc/ssh/lt-sshd-lab/sshd_config"
HOST_KEY="/etc/ssh/lt-sshd-lab/ssh_host_ed25519_key"
AUTH_KEYS="/home/lt_ssh_admin/.ssh/authorized_keys"
UNIT="lt-sshd-lab.service"

if [[ ! -f "${CFG}" || ! -f "/etc/systemd/system/${UNIT}" ]]; then
  printf 'ERROR: Stage 2 build objects not found. Complete Stage 2 Build before running break.\n' >&2
  exit 1
fi

# 1. Prepend an insecure top-of-file override (OpenSSH first-match-wins trap!).
TMP_CFG="$(mktemp /var/tmp/lt_ssh_break.XXXXXX)"
trap 'rm -f -- "${TMP_CFG}"' EXIT
{
  printf '# temp maintenance override\n'
  printf 'PermitRootLogin yes\n'
  printf 'PasswordAuthentication yes\n'
  cat "${CFG}"
} > "${TMP_CFG}"
cat "${TMP_CFG}" > "${CFG}"

# 2. Break host private key permissions (0644 -> sshd refuses to start!).
if [[ -f "${HOST_KEY}" ]]; then
  chmod 0644 "${HOST_KEY}"
fi

# 3. Break authorized_keys permissions (0666 -> StrictModes rejects key login!).
if [[ -f "${AUTH_KEYS}" ]]; then
  chmod 0666 "${AUTH_KEYS}"
fi

# 4. Restart isolated unit (expected to fail due to host key permissions, populating journalctl).
systemctl restart "${UNIT}" >/dev/null 2>&1 || true
