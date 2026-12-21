#!/usr/bin/env bash
# Stage 4: Cold On-Call Incident — stages 3 realistic multi-layer faults silently.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "${SCRIPT_DIR}/setup-build.sh"

# Ensure ltpulse user exists
if ! id -u ltpulse >/dev/null 2>&1; then
  useradd --system --no-create-home --shell /sbin/nologin ltpulse
fi

# Fault 1: Lock down server.py to 0600 root:root (breaks once switched to User=ltpulse)
chown root:root /opt/lt-pulse/server.py
chmod 0600 /opt/lt-pulse/server.py

# Fault 2: Wrong PORT & APP_ENV in EnvironmentFile
cat <<'ENVEOF' > /etc/lt-pulse/pulse.env
PORT=8089
APP_ENV=staging
ENVEOF
chown root:ltpulse /etc/lt-pulse/pulse.env
chmod 0640 /etc/lt-pulse/pulse.env

# Fault 3: Broken ExecStart path, insecure User=root, Restart=no, disabled
cat <<'UNITEOF' > /etc/systemd/system/lt-pulse.service
[Unit]
Description=Linuxtro Pulse Health Service
After=network.target

[Service]
Type=simple
User=root
EnvironmentFile=/etc/lt-pulse/pulse.env
ExecStart=/usr/bin/python3 /opt/lt-pulse/srv.py
Restart=no

[Install]
WantedBy=multi-user.target
UNITEOF

systemctl daemon-reload
systemctl disable lt-pulse.service >/dev/null 2>&1 || true
# Trigger one real start attempt so journalctl immediately has realistic failure logs
systemctl start lt-pulse.service >/dev/null 2>&1 || true
