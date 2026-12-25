# Post-Mortem — `11-disk-inodes-openfiles-sysctl`

## Root Cause Summary (Stage 4 Incident)

Three classic Linux kernel and storage failure modes struck simultaneously:

1. **Deleted-But-Open Log File ("Ghost Disk Full")**
   - Someone ran `rm /srv/lt_m11_inc/logs/worker-events.log` while `lt-m11-inc-worker.service` still held file descriptor 3 open to that inode.
   - In Linux, unlinking a filename hides it from `ls` and `du`, but the kernel does **not** reclaim data blocks until the last open file descriptor is closed. That is why `df -h` reported ~95% full while `du -sh` reported almost nothing.
   - Restarting `lt-m11-inc-worker.service` closed the deleted fd, reclaimed all 54 MiB immediately, and opened a clean new `worker-events.log`.
2. **Inode Exhaustion (`df -i` = 100%)**
   - Hundreds of tiny 0-byte `stale-*.sess` files accumulated in `/srv/lt_m11_inc/spool/cache/`, consuming 100% of the filesystem's inodes while using less than 10% of its data blocks.
   - Because every new file requires a free inode, writes failed with `No space left on device`. Targeted cleanup via `find ... -delete` freed the inodes while preserving `critical-state.json`.
3. **`/etc/sysctl.d/` Last-File-Wins Override**
   - `sysctl --system` processes `/etc/sysctl.d/*.conf` in sorted order where **later files override earlier ones** (the exact opposite of OpenSSH's first-match-wins).
   - `/etc/sysctl.d/99-lt-m11-override.conf` silently reverted all settings from `50-lt-m11-inc.conf` every time `sysctl --system` ran.

## Production Prevention Checklist

- **Never `rm` active log files directly:** use `logrotate` with `copytruncate` or `postrotate` service reload (`SIGHUP`/`SIGUSR1`), or truncate in place (`: > app.log`) in an emergency.
- **Monitor both disk space (`df -h`) AND inode usage (`df -i`):** alert at 80% on both metrics, and schedule TTL cleanup (`systemd-tmpfiles` or `find -mtime +7 -delete`) for cache/session/spool directories.
- **Audit `/etc/sysctl.d/` precedence after changes:** run `sysctl --system` and verify final live values with `sysctl <key>` so higher-numbered files never silently undo your tuning.
