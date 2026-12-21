#!/usr/bin/env bash
# Stage 4: Cold Incident — real cgroup OOM-kill (MemoryMax=8M), missing worker.conf & heartbeat dir, uncapped CPU/Tasks.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "${SCRIPT_DIR}/setup-build.sh"

# Fault 1: Remove required config and runtime heartbeat dir
rm -rf /etc/lt-worker /var/tmp/lt_worker

# Fault 2: Unit with way-too-tight MemoryMax=8M (triggers real cgroup oom-kill!) and uncapped CPU/Tasks
cat <<'UNITEOF' > /etc/systemd/system/lt-worker.service
[Unit]
Description=Linuxtro Cgroup Worker
After=network.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 /opt/lt-worker/worker.py
MemoryMax=8M
Restart=no

[Install]
WantedBy=multi-user.target
UNITEOF

systemctl daemon-reload
systemctl disable lt-worker.service >/dev/null 2>&1 || true
# Trigger one real start attempt so cgroup OOM-kill / missing-file crash shows up in journald
systemctl start lt-worker.service >/dev/null 2>&1 || true
