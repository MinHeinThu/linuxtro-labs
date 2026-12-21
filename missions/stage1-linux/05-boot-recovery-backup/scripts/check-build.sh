#!/usr/bin/env bash
# Stage 2/3 verification for 05-boot-recovery-backup.
set -euo pipefail
# shellcheck source=../../../../cli/lib/grading.sh
source "${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh"

# 1. Live ledger data intact and secret.key hardened
expected_sha="$(cat /var/lib/lt-lab/m05_ledger.sha256 2>/dev/null || true)"
actual_sha="$(sha256sum /srv/lt_ledger/ledger.csv 2>/dev/null | awk '{print $1}' || true)"
if [[ -n "${expected_sha}" && "${actual_sha}" == "${expected_sha}" ]]; then
  check_pass "Live /srv/lt_ledger/ledger.csv integrity verified (sha256 match)"
else
  check_fail "Live /srv/lt_ledger/ledger.csv missing or modified" "Restore /srv/lt_ledger/ledger.csv from your backup archive if it was corrupted"
fi

sec_perm="$(stat -c '%a' /srv/lt_ledger/secret.key 2>/dev/null || echo 777)"
if [[ -f /srv/lt_ledger/secret.key && "${sec_perm}" == "600" ]]; then
  check_pass "/srv/lt_ledger/secret.key exists with hardened mode 0600"
else
  check_fail "/srv/lt_ledger/secret.key missing or mode is '${sec_perm}' (must be 0600)" "Preserve/restore 0600 permissions on /srv/lt_ledger/secret.key"
fi

# 2. Backup script executable & backup archive + checksum + mirror valid
if [[ -x /opt/lt-backup/backup.sh ]]; then
  check_pass "Backup script /opt/lt-backup/backup.sh is executable"
else
  check_fail "Backup script /opt/lt-backup/backup.sh missing or not executable" "Create /opt/lt-backup/backup.sh and chmod 0755"
fi

if [[ -f /var/backups/lt_ledger/latest.tar.gz && -f /var/backups/lt_ledger/latest.tar.gz.sha256 ]] \
  && sha256sum -c /var/backups/lt_ledger/latest.tar.gz.sha256 >/dev/null 2>&1 \
  && tar -tzf /var/backups/lt_ledger/latest.tar.gz 2>/dev/null | grep -q 'ledger\.csv'; then
  check_pass "Archive latest.tar.gz exists, contains ledger.csv, and passes sha256sum -c"
else
  check_fail "latest.tar.gz or latest.tar.gz.sha256 missing/invalid" "Run lt-backup.service and verify 'sha256sum -c /var/backups/lt_ledger/latest.tar.gz.sha256'"
fi

if [[ -f /var/backups/lt_ledger/mirror/ledger.csv ]]; then
  check_pass "Rsync mirror /var/backups/lt_ledger/mirror/ contains ledger.csv"
else
  check_fail "Rsync mirror /var/backups/lt_ledger/mirror/ missing ledger.csv" "Sync /srv/lt_ledger/ to /var/backups/lt_ledger/mirror/ with rsync -a --delete"
fi

# 3. Systemd timer active & enabled
if systemctl is-active --quiet lt-backup.timer && systemctl is-enabled --quiet lt-backup.timer 2>/dev/null; then
  check_pass "lt-backup.timer is active and enabled"
else
  check_fail "lt-backup.timer is not active and enabled" "Check 'systemctl status lt-backup.timer' and 'systemd-analyze verify'"
fi

# 4. Isolated mount tab file validates cleanly
if [[ -f /etc/lt-backup/data.fstab ]] && grep -q '/var/tmp/lt_m05_mnt' /etc/lt-backup/data.fstab \
  && findmnt --verify --tab-file /etc/lt-backup/data.fstab >/dev/null 2>&1; then
  check_pass "/etc/lt-backup/data.fstab passes findmnt --verify cleanly"
else
  check_fail "/etc/lt-backup/data.fstab missing or fails findmnt --verify" "Run 'findmnt --verify --tab-file /etc/lt-backup/data.fstab' to see exact errors"
fi

check_summary "05-boot-recovery-backup" "build"
