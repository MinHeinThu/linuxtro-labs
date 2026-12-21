# Stage 4 · On-Call Incident Ticket — Ledger Data Wiped & Backup Timer Broken

> Severity: P1 · Production Data Loss & Backup Automation Outage
> Host: This Rocky Linux VM | Scope: `/srv/lt_ledger`, `/var/backups/lt_ledger`, `lt-backup.service`, `lt-backup.timer`, `/etc/lt-backup/data.fstab`

## Symptom
1. Accidental operator deletion corrupted `/srv/lt_ledger/` (critical ledger data missing/altered and secret key permissions exposed).
2. Automated nightly backups (`lt-backup.timer` / `lt-backup.service`) are failing to schedule or execute.
3. Pre-reboot validation on `/etc/lt-backup/data.fstab` is failing.

## Acceptance Criteria (Required to Close Ticket)
1. **Verified Data Restore:** `/srv/lt_ledger/{ledger.csv,config.ini,secret.key}` are restored cleanly from the verified backup in `/var/backups/lt_ledger/known-good.tar.gz` (original content intact and `secret.key` hardened to mode `0600`).
2. **Backup Automation Repaired:** `lt-backup.timer` is `active` and `enabled`, and running `sudo systemctl start lt-backup.service` succeeds and refreshes `/var/backups/lt_ledger/latest.tar.gz` + valid `latest.tar.gz.sha256` + `mirror/`.
3. **Mount Tab Clean:** `findmnt --verify --tab-file /etc/lt-backup/data.fstab` exits cleanly with `0` errors.

## Rules
- Never touch host `/etc/fstab`.
- Inspect `known-good.tar.gz` with `sha256sum -c` and `tar -tzvf` before extracting.
- When repaired, run: `sudo lt-lab check 05-boot-recovery-backup`
