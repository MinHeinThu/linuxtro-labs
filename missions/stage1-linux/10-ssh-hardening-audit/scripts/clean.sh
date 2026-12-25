#!/usr/bin/env bash
# clean.sh — Idempotent cleanup for 10-ssh-hardening-audit.
# NEVER touches host sshd.service, /etc/ssh/sshd_config, or SELinux port 22.
set -euo pipefail

for unit in lt-sshd-lab.service lt-sshd-inc.service; do
  systemctl disable --now "${unit}" >/dev/null 2>&1 || true
  rm -f -- "/etc/systemd/system/${unit}"
  systemctl reset-failed "${unit}" >/dev/null 2>&1 || true
done
systemctl daemon-reload

rm -rf /etc/ssh/lt-sshd-lab /etc/ssh/lt-sshd-inc /srv/lt_ssh_lab /srv/lt_ssh_inc
rm -f -- /run/lt-sshd-lab.pid /run/lt-sshd-inc.pid
find /var/tmp -maxdepth 1 -name 'lt_ssh_*' -exec rm -rf -- {} +

for u in lt_ssh_admin lt_ssh_blocked lt_inc_ssh lt_inc_denied; do
  if id "${u}" >/dev/null 2>&1; then
    userdel -r "${u}" 2>/dev/null || true
  fi
  if getent group "${u}" >/dev/null 2>&1; then
    groupdel "${u}" 2>/dev/null || true
  fi
done

if command -v semanage >/dev/null 2>&1; then
  for p in 2222 2223; do
    if semanage port -l -C 2>/dev/null | grep -Eq "ssh_port_t.*${p}"; then
      semanage port -d -t ssh_port_t -p tcp "${p}" 2>/dev/null || true
    fi
  done
fi
