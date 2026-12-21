#!/usr/bin/env bash
# Clean teardown for 01-systemd-service-ops — removes ONLY lt-pulse artifacts.
set -euo pipefail

systemctl stop lt-pulse.service >/dev/null 2>&1 || true
systemctl disable lt-pulse.service >/dev/null 2>&1 || true
rm -f /etc/systemd/system/lt-pulse.service
rm -rf /etc/systemd/system/lt-pulse.service.d
systemctl daemon-reload >/dev/null 2>&1 || true
systemctl reset-failed lt-pulse.service >/dev/null 2>&1 || true

rm -rf /opt/lt-pulse /etc/lt-pulse

if id -u ltpulse >/dev/null 2>&1; then
  userdel ltpulse >/dev/null 2>&1 || true
fi
