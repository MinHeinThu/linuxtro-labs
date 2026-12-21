# Post-Mortem — `06-perf-crash-triage`

## Root Cause Summary (Stage 4 Cold Incident)
1. **Tight Cgroup OOM-Kill:** `MemoryMax=8M` forced the kernel OOM killer to terminate Python 3 immediately on startup (`Result: oom-kill`, exit code `137`). Raising `MemoryMax` to `128M` gave realistic headroom while still protecting the host.
2. **Missing Runtime File & Directory:** `/etc/lt-worker/worker.conf` and `/var/tmp/lt_worker` were absent — immediately visible via `journalctl -u lt-worker` or `strace -e trace=openat`.
3. **Uncapped CPU/Tasks:** `CPUQuota` and `TasksMax` were unset, leaving the host vulnerable to CPU/fork storms.

## Repeatable Triage Playbook (Performance & Crash Triage)
1. `systemctl status <unit>` + `journalctl -u <unit>` — look for `oom-kill`, `status=137`, or missing-file exceptions.
2. `systemctl show <unit> -p MemoryMax -p CPUQuotaPerSecUSec -p TasksMax` — inspect actual kernel cgroup caps.
3. `vmstat 1 3` + `systemd-cgtop -n 1 --batch` — check host-wide vs per-service CPU/memory pressure.
4. `strace -e trace=openat <cmd>` — expose exact `ENOENT`/`EACCES` file failures when app logs are unclear.
