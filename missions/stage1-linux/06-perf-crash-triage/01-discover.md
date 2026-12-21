# Stage 1 · Discover — cgroups v2, OOM Kills & System Call Tracing

> Time: 10 minutes | Goal: Learn the 4 core tools to diagnose OOM kills, CPU/memory limits, and silent missing-file crashes.

## Mental Model

1. **cgroups v2 Resource Isolation:** Every `systemd` service runs in its own cgroup under `/sys/fs/cgroup/system.slice/<unit>/`. Setting `MemoryMax=`, `CPUQuota=`, and `TasksMax=` stops a single buggy service from starving the whole server.
2. **Cgroup OOM Kills:** If `MemoryMax=` is set too low (e.g., `8M` for a Python process that needs ~20M), the kernel immediately kills it with `SIGKILL` (`Result: oom-kill`, exit status `137`). You see this right in `systemctl status` and `journalctl` — never set `MemoryMax=infinity` as a lazy fix; pick a realistic cap (`128M`).
3. **`strace` Shows Truth at the Syscall Layer:** When an app fails with a vague error, `strace -e trace=openat ...` reveals the exact file path returning `-1 ENOENT (No such file or directory)` or `-1 EACCES (Permission denied)`.

## Atomic Inspection Commands (Run One by One on Your VM)

1. **Inspect CPU, memory, and swap behavior over 3 intervals:**
   ```bash
   vmstat 1 3
   ```
   - **What to read:** Ignore line 1 (average since boot); read lines 2–3 (`r` run queue, `si`/`so` swap activity, `us`/`sy`/`id`/`wa` CPU).

2. **Check per-service live cgroup v2 resource usage:**
   ```bash
   systemd-cgtop -n 1 --batch | head -n 15
   ```
   - **What to read:** Shows `Tasks`, `%CPU`, and `Memory` grouped by systemd slice/service.

3. **Inspect effective cgroup resource limits on any service:**
   ```bash
   systemctl show sshd -p MemoryMax -p CPUQuotaPerSecUSec -p TasksMax
   ```
   - **What to read:** Exact active kernel limits applied to that service.

4. **Trace file-open syscalls to catch missing files:**
   ```bash
   strace -e trace=openat cat /tmp/no_such_lt_file 2>&1 | tail -n 5
   ```
   - **What to read:** Look for `openat(..., "/tmp/no_such_lt_file", ...) = -1 ENOENT`.

When ready, start Stage 2 (Build):
  sudo lt-lab start 06-perf-crash-triage
