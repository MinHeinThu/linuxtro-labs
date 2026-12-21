#!/usr/bin/env bash
# Stage 3: Silently inject realistic faults into the learner's working lt-pulse build.
set -euo pipefail

# Fault 1: Remove read/exec access for non-root ltpulse on server.py
if [[ -f /opt/lt-pulse/server.py ]]; then
  chown root:root /opt/lt-pulse/server.py
  chmod 0600 /opt/lt-pulse/server.py
fi

# Fault 2: Drift PORT in pulse.env away from 8081
if [[ -f /etc/lt-pulse/pulse.env ]]; then
  if grep -q '^PORT=' /etc/lt-pulse/pulse.env; then
    sed -i 's/^PORT=.*/PORT=9091/' /etc/lt-pulse/pulse.env
  else
    printf 'PORT=9091\n' >> /etc/lt-pulse/pulse.env
  fi
fi

# Fault 3: Disable boot persistence and restart so failure shows up in systemd/journald
systemctl disable lt-pulse.service >/dev/null 2>&1 || true
systemctl restart lt-pulse.service >/dev/null 2>&1 || true
