#!/usr/bin/env bash
# setup-incident.sh — Stage 4 Cold Incident setup for 10-ssh-hardening-audit (isolated port 2223).
# NEVER touches host /etc/ssh/sshd_config or host sshd.service on port 22.
set -euo pipefail

INC_SSH_DIR="/etc/ssh/lt-sshd-inc"
INC_CONF_D="${INC_SSH_DIR}/conf.d"
INC_KEYS_DIR="/srv/lt_ssh_inc/keys"
UNIT_FILE="/etc/systemd/system/lt-sshd-inc.service"
PORT="2223"

# Clean previous Stage 4 incident state cleanly (mission-scoped only).
systemctl disable --now lt-sshd-inc.service >/dev/null 2>&1 || true
rm -f -- "${UNIT_FILE}" /run/lt-sshd-inc.pid
systemctl daemon-reload
systemctl reset-failed lt-sshd-inc.service >/dev/null 2>&1 || true

rm -rf "${INC_SSH_DIR}" /srv/lt_ssh_inc

# Defect 1: Ensure TCP/2223 is NOT labeled ssh_port_t in SELinux (causes bind Permission denied under Enforcing).
if command -v semanage >/dev/null 2>&1; then
  if semanage port -l -C 2>/dev/null | grep -Eq "ssh_port_t.*${PORT}"; then
    semanage port -d -t ssh_port_t -p tcp "${PORT}" 2>/dev/null || true
  fi
fi

for u in lt_inc_ssh lt_inc_denied; do
  if id "${u}" >/dev/null 2>&1; then
    userdel -r "${u}" 2>/dev/null || true
  fi
  if getent group "${u}" >/dev/null 2>&1; then
    groupdel "${u}" 2>/dev/null || true
  fi
done

# Create incident users:
# Defect 5: lt_inc_ssh is left LOCKED ('!!' in /etc/shadow) — OpenSSH rejects even valid key auth!
useradd -m -s /bin/bash lt_inc_ssh
# lt_inc_denied is unlocked and has a valid key so AllowUsers denial is genuinely tested.
useradd -m -s /bin/bash lt_inc_denied
usermod -p '*' lt_inc_denied

install -d -m 0755 -o root -g root "${INC_SSH_DIR}" "${INC_CONF_D}"
ssh-keygen -q -t ed25519 -N "" -f "${INC_SSH_DIR}/ssh_host_ed25519_key"
chown root:root "${INC_SSH_DIR}/ssh_host_ed25519_key" "${INC_SSH_DIR}/ssh_host_ed25519_key.pub"
# Defect 2: Host private key is world-readable (0644 -> sshd rejects it!).
chmod 0644 "${INC_SSH_DIR}/ssh_host_ed25519_key"
chmod 0644 "${INC_SSH_DIR}/ssh_host_ed25519_key.pub"

# Defect 3: OpenSSH "first match wins" drop-in overrides the hardened directives at the bottom of sshd_config!
cat > "${INC_CONF_D}/01-vendor-legacy.conf" <<'EOF'
# Legacy cloud/vendor defaults (loaded first!)
PermitRootLogin yes
PasswordAuthentication yes
KbdInteractiveAuthentication yes
X11Forwarding yes
MaxAuthTries 6
EOF
chmod 0644 "${INC_CONF_D}/01-vendor-legacy.conf"

cat > "${INC_SSH_DIR}/sshd_config" <<'EOF'
# Isolated Bastion SSHD Configuration (Port 2223)
Include /etc/ssh/lt-sshd-inc/conf.d/*.conf

Port 2223
ListenAddress 127.0.0.1
PidFile /run/lt-sshd-inc.pid
HostKey /etc/ssh/lt-sshd-inc/ssh_host_ed25519_key

# Hardened baseline below
PermitRootLogin no
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitEmptyPasswords no
MaxAuthTries 3
X11Forwarding no
StrictModes yes
UsePAM yes
AllowUsers lt_inc_ssh
EOF
chmod 0644 "${INC_SSH_DIR}/sshd_config"

# Client keys
install -d -m 0700 -o root -g root "${INC_KEYS_DIR}"
ssh-keygen -q -t ed25519 -N "" -f "${INC_KEYS_DIR}/lt_inc_ssh_ed25519"
chmod 0600 "${INC_KEYS_DIR}/lt_inc_ssh_ed25519"

ssh-keygen -q -t ed25519 -N "" -f "${INC_KEYS_DIR}/lt_inc_denied_ed25519"
chmod 0600 "${INC_KEYS_DIR}/lt_inc_denied_ed25519"

# Defect 4: StrictModes violation on lt_inc_ssh ~/.ssh (0777) and authorized_keys (0666 owned by root:root)!
mkdir -p /home/lt_inc_ssh/.ssh
cp -- "${INC_KEYS_DIR}/lt_inc_ssh_ed25519.pub" /home/lt_inc_ssh/.ssh/authorized_keys
chown root:root /home/lt_inc_ssh/.ssh /home/lt_inc_ssh/.ssh/authorized_keys
chmod 0777 /home/lt_inc_ssh/.ssh
chmod 0666 /home/lt_inc_ssh/.ssh/authorized_keys

# Valid key setup for lt_inc_denied (to prove AllowUsers blocks it!)
install -d -m 0700 -o lt_inc_denied -g lt_inc_denied /home/lt_inc_denied/.ssh
install -m 0600 -o lt_inc_denied -g lt_inc_denied \
  "${INC_KEYS_DIR}/lt_inc_denied_ed25519.pub" /home/lt_inc_denied/.ssh/authorized_keys

if command -v restorecon >/dev/null 2>&1; then
  restorecon -RF "${INC_SSH_DIR}" /home/lt_inc_ssh/.ssh /home/lt_inc_denied/.ssh 2>/dev/null || true
fi

# Systemd unit for isolated incident bastion
cat > "${UNIT_FILE}" <<'EOF'
[Unit]
Description=Linuxtro Isolated Bastion SSHD Incident Service (Port 2223)
After=network.target

[Service]
Type=simple
ExecStartPre=/usr/sbin/sshd -t -f /etc/ssh/lt-sshd-inc/sshd_config
ExecStart=/usr/sbin/sshd -D -f /etc/ssh/lt-sshd-inc/sshd_config
ExecReload=/bin/kill -HUP $MAINPID
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable lt-sshd-inc.service >/dev/null 2>&1 || true
# Expected to fail right now so real error entries appear in journalctl -u lt-sshd-inc.
systemctl start lt-sshd-inc.service >/dev/null 2>&1 || true

printf 'Incident environment ready for lt-sshd-inc.service on 127.0.0.1:%s (host port 22 untouched).\n' "${PORT}"
