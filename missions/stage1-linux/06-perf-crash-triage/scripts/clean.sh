#!/usr/bin/env bash
# Clean teardown for 06-perf-crash-triage.
set -euo pipefail

systemctl stop lt-worker.service >/dev/null 2>&1 || true
systemctl disable lt-worker.service >/dev/null 2>&1 || true
rm -f /etc/systemd/system/lt-worker.service
rm -rf /etc/systemd/system/lt-worker.service.d
systemctl daemon-reload >/dev/null 2>&1 || true
systemctl reset-failed lt-worker.service >/dev/null 2>&1 || true

rm -rf /opt/lt-worker /etc/lt-worker /var/tmp/lt_worker
