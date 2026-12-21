# Post-Mortem — `02-storage-lvm-survival`

## Root Cause Summary (Stage 4 Cold Incident)
1. **Broken Mount Unit:** `/etc/systemd/system/srv-lt_appdata.mount` pointed to a non-existent `UUID` and included an invalid mount option (`badopt`), preventing systemd from mounting `/srv/lt_appdata`.
2. **Capacity Exhaustion / Undersized LV:** `lv_lt_data` was only 320 MiB while `vg_lt_app` had >350 MiB of free extents (`VFree` in `vgs`). Extending with `lvextend -r` (or `lvextend` + `xfs_growfs /srv/lt_appdata`) grew the live XFS filesystem online with zero data loss.

## Repeatable Triage Playbook (Storage & Mount Failure)
1. `systemctl status <unit>.mount` + `journalctl -u <unit>.mount -n 20` — read exact mount failure reason.
2. `systemctl cat <unit>.mount` (or inspect `/etc/fstab`) — verify `What=` UUID/device, `Where=`, `Type=`, `Options=`.
3. `lsblk -f` + `sudo blkid` — compare configured UUID/device against real block devices.
4. `sudo pvs && sudo vgs && sudo lvs` — check free VG extents before expanding.
5. `df -hT` + `df -i` — verify both space AND inode usage, and confirm the filesystem actually grew after `lvextend`.

## Production Prevention
- Always test mounts before rebooting (`mount -a` or `systemctl daemon-reload && systemctl start <unit>.mount`).
- Use `lvextend -r` (`--resizefs`) so LV and filesystem never drift out of sync.
- Never run `mkfs` during troubleshooting — verify data exists with `blkid` and `lsblk -f` first.
