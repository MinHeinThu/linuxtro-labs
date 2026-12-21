#!/usr/bin/env bash
# Stage 3: Silently remove worker.conf and drop a tight MemoryMax=8M override to trigger real OOM-kill.
set -euo pipefail

rm -f /etc/lt-worker/worker.conf
if [[ -f /etc/systemd/system/lt-worker.service ]]; then
  sed -i 's/^MemoryMax=.*/MemoryMax=8M/' /etc/systemd/system/lt-worker.service
fi
systemctl daemon-reload
systemctl restart lt-worker.service >/dev/null 2>&1 || true
