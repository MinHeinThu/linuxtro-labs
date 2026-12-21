# Stage 1 · Discover — Systemd Timers, Backups & Fstab Verification

> Time: 10 minutes | Goal: Learn the 4 core tools for scheduled automation, verified backups, and preventing boot-breaking mount errors.

## Mental Model

1. **Backups are useless until restored and verified:** Always pair `tar`/`rsync` archives with `sha256sum` checks and preserve permissions (`-p` / `-a`).
2. **`systemd.timer` replaces legacy cron on modern Linux:** A `.timer` unit triggers a matching `Type=oneshot` `.service` unit, supports `Persistent=true` (catches up missed runs after downtime), and logs cleanly into `journalctl`.
3. **Never reboot blind after editing mount config:** Always validate mount tables with `findmnt --verify` (or `--tab-file <file>` for isolated testing) so a syntax typo never drops a production server into emergency mode.

## Atomic Inspection Commands (Run One by One on Your VM)

1. **List active systemd timers and next run times:**
   ```bash
   systemctl list-timers --all --no-pager
   ```
   - **What to read:** `NEXT`, `LEFT`, `LAST`, `UNIT`, and `ACTIVATES`.

2. **Test a systemd calendar schedule expression before saving:**
   ```bash
   systemd-analyze calendar "daily"
   ```
   - **What to read:** Shows `Normalized form` and `Next elapse` — catches typos like `everynight` immediately.

3. **Validate mount table syntax safely without rebooting:**
   ```bash
   findmnt --verify
   ```
   - **What to read:** Reports errors/warnings in mount specs before they can break boot.

4. **Inspect contents of a tar.gz archive without extracting:**
   ```bash
   tar -tzvf /path/to/archive.tar.gz
   ```
   - **What to read:** Lists permissions, owners, sizes, and paths inside the archive before restoring.

When ready, start Stage 2 (Build):
  sudo lt-lab start 05-boot-recovery-backup
