#!/usr/bin/env bash
# Stage 4: Cold Incident — stages wrong /etc/hosts IP, loopback-only bind, and blocked firewalld port.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "${SCRIPT_DIR}/setup-build.sh"

cat <<'ENVEOF' > /etc/lt-netapp/netapp.env
BIND_HOST=127.0.0.1
PORT=8082
ENVEOF

cat <<'UNITEOF' > /etc/systemd/system/lt-netapp.service
[Unit]
Description=Linuxtro Networked API
After=network.target

[Service]
Type=simple
EnvironmentFile=/etc/lt-netapp/netapp.env
ExecStart=/usr/bin/python3 /opt/lt-netapp/server.py
Restart=on-failure

[Install]
WantedBy=multi-user.target
UNITEOF

systemctl daemon-reload
systemctl enable --now lt-netapp.service >/dev/null 2>&1 || true

# Inject stale host mapping (TEST-NET-2 documentation IP)
sed -i '/[[:space:]]api\.lt-lab\.local$/d' /etc/hosts
printf '198.51.100.99 api.lt-lab.local\n' >> /etc/hosts

# Ensure firewalld is active and blocks 8082/tcp while keeping ssh open
systemctl enable --now firewalld >/dev/null 2>&1 || true
firewall-cmd --permanent --add-service=ssh >/dev/null 2>&1 || true
firewall-cmd --permanent --remove-port=8082/tcp >/dev/null 2>&1 || true
firewall-cmd --reload >/dev/null 2>&1 || true
