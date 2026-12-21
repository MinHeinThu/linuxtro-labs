# Stage 4 · On-Call Incident Ticket — `/srv/lt_appdata` Down & Out of Space

> Severity: P1 · Storage Volume Failed to Mount & Capacity Upgrade Required
> Host: This Rocky Linux VM | Scope: `vg_lt_app`, `lv_lt_data`, `/srv/lt_appdata`, `srv-lt_appdata.mount`

## Symptom
After storage maintenance, `/srv/lt_appdata` failed to mount via `srv-lt_appdata.mount`. At the same time, the application team needs at least **500 MiB** of usable filesystem capacity on `/srv/lt_appdata`.

## Acceptance Criteria (Required to Close Ticket)
1. `/srv/lt_appdata` is mounted from `/dev/vg_lt_app/lv_lt_data` with filesystem type `xfs`.
2. **Zero data loss:** Existing customer file `/srv/lt_appdata/orders.db` must remain intact with its original content (do NOT reformat the volume!).
3. Logical Volume `lv_lt_data` is expanded to at least **500 MiB**.
4. The mounted XFS filesystem reported by `df -BM /srv/lt_appdata` has usable total size of at least **480 MiB** (LV and filesystem both resized).
5. `srv-lt_appdata.mount` is `active (mounted)` and `enabled` so it survives reboot cleanly.

## Rules
- Never touch `/dev/vda` or host `/etc/fstab`.
- Investigate with `systemctl status srv-lt_appdata.mount`, `journalctl -u srv-lt_appdata.mount`, `systemctl cat srv-lt_appdata.mount`, `blkid`, `vgs`, `lvs`, and `df -hT`.
- When repaired, run: `sudo lt-lab check 02-storage-lvm-survival`
