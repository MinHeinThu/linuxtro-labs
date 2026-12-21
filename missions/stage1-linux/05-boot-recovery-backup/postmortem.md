# Post-Mortem — `05-boot-recovery-backup`

## Root Cause Summary (Stage 4 Cold Incident)
1. **Unverified Operator Deletion:** `/srv/lt_ledger/ledger.csv` was wiped and `secret.key` permissions were loosened to `0644`. Verifying `known-good.tar.gz.sha256` and restoring with `tar -xzpf` recovered exact state + permissions.
2. **Silent Backup Pipeline Failure:** `/opt/lt-backup/backup.sh` lost its execute bit (`0644`), and `lt-backup.timer` had an invalid `OnCalendar=everynight` expression (`systemd-analyze calendar` catches this instantly).
3. **Invalid Mount Table Entry:** `/etc/lt-backup/data.fstab` had malformed fields/options that would have broken boot if placed in `/etc/fstab`. `findmnt --verify --tab-file` caught it safely before reboot.

## Repeatable Triage Playbook (Backup & Boot Safety)
1. `sha256sum -c <archive>.sha256` — verify backup integrity before restoring.
2. `tar -tzvf <archive>` — inspect paths and modes before extracting.
3. `systemd-analyze calendar "<expr>"` + `systemctl list-timers --all` — verify schedule syntax and next run.
4. `findmnt --verify` (or `--tab-file`) — ALWAYS validate mount configs before rebooting a server.
