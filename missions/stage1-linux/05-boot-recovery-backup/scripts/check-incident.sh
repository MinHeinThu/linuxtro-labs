#!/usr/bin/env bash
# Stage 4 Cold Incident verification for 05-boot-recovery-backup.
set -euo pipefail
# shellcheck source=../../../../cli/lib/grading.sh
source "${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh"

expected_sha="$(cat /var/lib/lt-lab/m05_ledger.sha256 2>/dev/null || true)"
actual_sha="$(sha256sum /srv/lt_ledger/ledger.csv 2>/dev/null | awk '{print $1}' || true)"
if [[ -n "${expected_sha}" && "${actual_sha}" == "${expected_sha}" ]]; then
  check_pass "Restored /srv/lt_ledger/ledger.csv matches original known-good checksum"
else
  check_fail "/srv/lt_ledger/ledger.csv missing or checksum mismatch" "Verify and extract /var/backups/lt_ledger/known-good.tar.gz into /srv"
fi

sec_perm="$(stat -c '%a' /srv/lt_ledger/secret.key 2>/dev/null || echo 777)"
if [[ -f /srv/lt_ledger/secret.key && "${sec_perm}" == "600" ]]; then
  check_pass "Security audit: /srv/lt_ledger/secret.key hardened to mode 0600"
else
  check_fail "Security audit failed: /srv/lt_ledger/secret.key mode is '${sec_perm}' (expected 0600)" "Run chmod 0600 /srv/lt_ledger/secret.key"
fi

if [[ -x /opt/lt-backup/backup.sh ]]; then
  check_pass "/opt/lt-backup/backup.sh is executable"
else
  check_fail "/opt/lt-backup/backup.sh is not executable" "Check permissions with ls -la /opt/lt-backup/backup.sh"
fi

if systemctl is-active --quiet lt-backup.timer && systemctl is-enabled --quiet lt-backup.timer 2>/dev/null; then
  check_pass "lt-backup.timer is active and enabled"
else
  check_fail "lt-backup.timer is not active and enabled" "Inspect 'systemctl cat lt-backup.timer' and test calendar with 'systemd-analyze calendar'"
fi

if [[ -f /var/backups/lt_ledger/latest.tar.gz && -f /var/backups/lt_ledger/latest.tar.gz.sha256 ]] \
  && sha256sum -c /var/backups/lt_ledger/latest.tar.gz.sha256 >/dev/null 2>&1 \
  && [[ -f /var/backups/lt_ledger/mirror/ledger.csv ]]; then
  check_pass "Fresh backup latest.tar.gz (+ sha256) and rsync mirror verified"
else
  check_fail "Fresh backup latest.tar.gz, checksum, or mirror missing" "Run 'sudo systemctl start lt-backup.service' after fixing backup.sh"
fi

if [[ -f /etc/lt-backup/data.fstab ]] && grep -q '/var/tmp/lt_m05_mnt' /etc/lt-backup/data.fstab \
  && findmnt --verify --tab-file /etc/lt-backup/data.fstab >/dev/null 2>&1; then
  check_pass "/etc/lt-backup/data.fstab passes findmnt --verify with zero errors"
else
  check_fail "/etc/lt-backup/data.fstab fails findmnt --verify" "Run 'findmnt --verify --tab-file /etc/lt-backup/data.fstab' to see exact line errors"
fi

check_summary "05-boot-recovery-backup" "incident"
