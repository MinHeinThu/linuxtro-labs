#!/usr/bin/env bash
# Clean teardown for 05-boot-recovery-backup.
set -euo pipefail

systemctl stop lt-backup.timer lt-backup.service >/dev/null 2>&1 || true
systemctl disable lt-backup.timer >/dev/null 2>&1 || true
rm -f /etc/systemd/system/lt-backup.timer /etc/systemd/system/lt-backup.service
systemctl daemon-reload >/dev/null 2>&1 || true
systemctl reset-failed lt-backup.timer lt-backup.service >/dev/null 2>&1 || true

rm -rf /srv/lt_ledger /var/backups/lt_ledger /opt/lt-backup /etc/lt-backup /var/tmp/lt_m05_mnt /var/lib/lt-lab/m05_ledger.sha256
