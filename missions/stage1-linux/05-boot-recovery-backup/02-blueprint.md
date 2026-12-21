# Stage 2 · Build From Blueprint — Automated Backup Timer & Mount Tab Check

## Scenario
Production ledger files live in `/srv/lt_ledger/` (`ledger.csv`, `config.ini`, and `secret.key` with mode `0600`).
Your job is to build a repeatable `systemd.timer` backup pipeline and validate an isolated mount tab file without touching host `/etc/fstab`.

## Acceptance Criteria (Build Spec)

1. **Backup Script (`/opt/lt-backup/backup.sh`):**
   - Executable (`chmod 0755`).
   - Creates `/var/backups/lt_ledger/latest.tar.gz` archiving `/srv/lt_ledger` while preserving permissions (`tar -czpf`).
   - Writes its SHA-256 checksum to `/var/backups/lt_ledger/latest.tar.gz.sha256` (verifiable via `sha256sum -c`).
   - Syncs `/srv/lt_ledger/` into `/var/backups/lt_ledger/mirror/` via `rsync -a --delete`.
2. **Systemd Oneshot Service & Timer:**
   - `/etc/systemd/system/lt-backup.service` (`Type=oneshot`, `ExecStart=/opt/lt-backup/backup.sh`).
   - `/etc/systemd/system/lt-backup.timer` (`OnCalendar=daily`, `Persistent=true`, `WantedBy=timers.target`).
   - Reload systemd, **enable & start** `lt-backup.timer`, and trigger `sudo systemctl start lt-backup.service` once to verify it succeeds cleanly.
3. **Isolated Mount Tab Validation (`/etc/lt-backup/data.fstab`):**
   - Create a valid 6-field fstab entry in `/etc/lt-backup/data.fstab` for `tmpfs /var/tmp/lt_m05_mnt tmpfs defaults,noauto 0 0` (ensure `/var/tmp/lt_m05_mnt` directory exists).
   - Confirm `findmnt --verify --tab-file /etc/lt-backup/data.fstab` exits `0`.

## Tool Palette
- Backup: `tar -czpf`, `sha256sum`, `rsync -a --delete`
- Timers: `systemd-analyze calendar`, `systemd-analyze verify`, `systemctl enable --now lt-backup.timer`, `systemctl list-timers`
- Mount verify: `findmnt --verify --tab-file /etc/lt-backup/data.fstab`
