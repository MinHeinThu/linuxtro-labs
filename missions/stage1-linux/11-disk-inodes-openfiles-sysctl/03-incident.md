# Stage 4 · On-Call Incident Ticket

> **Severity:** SEV-1 (Storage Full Alerts + File Creation Failures + Kernel Tuning Drift)  
> **Service:** Isolated Worker Storage (`/srv/lt_m11_inc/`) & Kernel Sysctl Baseline  
> **Safety:** NEVER touch host `/etc/fstab`, `/dev/vda`, or disable SELinux.

## Observable Symptoms

1. **Disk-full alert on `/srv/lt_m11_inc/logs`:** Monitoring reports `/srv/lt_m11_inc/logs` is nearly **100% full**, yet running `du -sh /srv/lt_m11_inc/logs` shows almost zero disk usage. The service `lt-m11-inc-worker.service` must remain up and logging normally.
2. **Spool write failures on `/srv/lt_m11_inc/spool`:** Jobs fail with `No space left on device` when trying to create new files in `/srv/lt_m11_inc/spool`, even though `df -h /srv/lt_m11_inc/spool` reports plenty of free megabytes. The critical file `/srv/lt_m11_inc/spool/critical-state.json` must **not** be lost or altered.
3. **Kernel tuning drift:** Even though `/etc/sysctl.d/50-lt-m11-inc.conf` contains the team's required kernel settings (`vm.swappiness = 10`, `fs.inotify.max_user_watches = 524288`, `net.ipv4.tcp_fin_timeout = 30`), live kernel parameters keep reverting to defaults after `sysctl --system` runs.

## Environment Scope

- Mounted storage paths:
  - `/srv/lt_m11_inc/logs` (backed by isolated loopback image)
  - `/srv/lt_m11_inc/spool` (backed by isolated loopback image; preserves `critical-state.json`)
- Service unit: `lt-m11-inc-worker.service` (writes to `/srv/lt_m11_inc/logs/worker-events.log`)
- Sysctl drop-ins: `/etc/sysctl.d/*lt-m11*`

## Acceptance Criteria

Investigate and remediate all three outages so that:

1. **Log Volume Reclaimed & Worker Healthy:** `/srv/lt_m11_inc/logs` stays mounted with **< 25%** disk usage, zero `(deleted)` open file descriptors pointing into `/srv/lt_m11_inc/logs`, and `lt-m11-inc-worker.service` is `active (running)` writing fresh entries to `/srv/lt_m11_inc/logs/worker-events.log`.
2. **Spool Inodes Reclaimed & Data Intact:** `/srv/lt_m11_inc/spool` stays mounted with **< 25%** inode usage (`df -i`), new files can be created inside it, and `/srv/lt_m11_inc/spool/critical-state.json` remains intact with its original content.
3. **Persistent Kernel Tuning Converges:** Running `sysctl --system` cleanly leaves live kernel values at `vm.swappiness = 10`, `fs.inotify.max_user_watches = 524288`, and `net.ipv4.tcp_fin_timeout = 30` with no conflicting override file reverting them.
4. **Host & SELinux Safety:** SELinux remains `Enforcing` and `/etc/fstab` contains no `lt_m11` entries.
