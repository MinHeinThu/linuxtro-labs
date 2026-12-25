# Stage 1 · Discover — Ghost Disk Full, Inode Exhaustion & Sysctl Precedence

Two of the most confusing Linux production outages happen when `No space left on device` fires even though normal commands seem to say the disk is empty. Understanding **file descriptors**, **inodes**, and **kernel sysctl persistence** turns a 2-hour panic into a 2-minute fix.

## Core Mental Model (3 Classic Kernel Mechanics)

1. **Deleted-But-Open Files ("Ghost Disk Full": `df -h` = 100%, `du -sh` = 1%)**
   - On Linux, `rm` only removes the **directory entry (filename)** — it does **not** free the disk blocks until **every running process closes its open file descriptor (fd)** pointing to that inode!
   - If an operator runs `rm huge.log` while a daemon is still writing to it, `du` can no longer see the filename, so `du` reports almost 0 bytes used while `df -h` still reports **100% full**!
   - **How to find it:** Inspect `/proc/*/fd` (`find /proc/[0-9]*/fd -ls 2>/dev/null | grep deleted`) or `lsof +L1` (if installed).
   - **How to fix safely:** Restart/reload the holding service (`systemctl restart <service>`) so it releases the deleted fd and opens a fresh log file — never just `stop` a production service without bringing it back up.
2. **Inode Exhaustion (`df -h` = 5% used, `df -i` = 100% IUse%)**
   - Every file and directory consumes **1 inode** (metadata slot). Even with gigabytes of free disk space, creating a 0-byte file fails with `No space left on device` if **inodes hit 100%** (typically caused by millions of tiny session, mail, or temp spool files).
   - **How to diagnose:** Always run `df -i` right after `df -h`, then count files per directory (`find <dir> -maxdepth 2 -type d` / `find <dir> -type f | wc -l`) and delete **only** the orphaned temp files — never wipe valid app configs.
3. **Persistent Kernel Tuning (`/etc/sysctl.d/*.conf` — Last File Wins)**
   - `sysctl -w key=val` changes a kernel parameter **immediately in memory**, but vanishes on reboot.
   - Persistent tuning lives in `/etc/sysctl.d/*.conf` and is loaded with `sysctl --system`.
   - **Precedence rule:** Unlike OpenSSH (first match wins), `sysctl --system` applies files in **lexicographical order — the LAST file wins** (so `99-override.conf` overrides `50-base.conf`!).

## Quick Atomic Inspections (Run on Your VM)

### 1. Check both disk blocks AND inode usage
```bash
df -h / && df -i /
```
- **What to read:** Compare `Use%` (blocks) with `IUse%` (inodes). Either reaching `100%` triggers `No space left on device`.

### 2. Inspect open deleted file descriptors via `/proc` (works without `lsof`)
```bash
sudo find /proc/[0-9]*/fd -mindepth 1 -maxdepth 1 -type l -printf '%p -> %l\n' 2>/dev/null | grep '(deleted)' | head -n 10
```
- **What to read:** Each line shows `/proc/<PID>/fd/<FD> -> <path> (deleted)`. Check `ps -fp <PID>` to identify the holding service.

### 3. Inspect live kernel sysctl values
```bash
sysctl vm.swappiness fs.inotify.max_user_watches net.ipv4.tcp_fin_timeout
```
- **What to read:** Shows the current in-memory kernel values (before any custom `/etc/sysctl.d/` tuning).

### 4. Inspect active sysctl drop-in load order
```bash
ls -1 /etc/sysctl.d/
```
- **What to read:** Higher numeric prefixes (like `99-*.conf`) load last and override lower-numbered files.
