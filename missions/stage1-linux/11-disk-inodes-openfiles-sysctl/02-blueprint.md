# Stage 2 · Blueprint — Isolated Storage Volumes, Log Daemon & Persistent Sysctl Tuning

> **VM Safety Rule:** NEVER modify host `/etc/fstab` or touch `/dev/vda` / `/dev/sda`. Mount only the isolated loopback images under `/var/tmp/lt_m11_*.img` manually via `mount -o loop`.

## Workspace Pre-Seeded on Your VM

- Isolated loopback disk images (pre-formatted ext4):
  - `/var/tmp/lt_m11_space.img` (64 MiB ext4 — for application logs)
  - `/var/tmp/lt_m11_inodes.img` (16 MiB ext4 with limited inodes — for job spool; contains a required `/keep-config.txt` file inside!)
- Target mount points:
  - `/srv/lt_m11/logs`
  - `/srv/lt_m11/spool`
- Pre-installed systemd unit (currently stopped): `lt-m11-logwriter.service` (writes periodic heartbeats to `/srv/lt_m11/logs/app-stream.log`)

## Requirements Specification

1. **Mount Isolated Loopback Volumes (Do NOT Edit `/etc/fstab`)**
   - Mount `/var/tmp/lt_m11_space.img` at `/srv/lt_m11/logs` (`mount -o loop`).
   - Mount `/var/tmp/lt_m11_inodes.img` at `/srv/lt_m11/spool` (`mount -o loop`).
   - Verify both mounts are healthy (`< 50%` disk usage and `< 50%` inode usage) and `/srv/lt_m11/spool/keep-config.txt` is intact.
   - Do **not** add `lt_m11` entries to `/etc/fstab`.

2. **Start & Enable `lt-m11-logwriter.service`**
   - Enable and start `lt-m11-logwriter.service`.
   - Verify it is `active (running)`, writing fresh heartbeat lines to `/srv/lt_m11/logs/app-stream.log`, with **zero** `(deleted)` open file descriptors under `/srv/lt_m11/logs`.

3. **Persistent Kernel Tuning (`/etc/sysctl.d/99-lt-m11-tuning.conf`)**
   - Create `/etc/sysctl.d/99-lt-m11-tuning.conf` configuring all three production parameters:
     - `vm.swappiness = 10`
     - `fs.inotify.max_user_watches = 524288`
     - `net.ipv4.tcp_fin_timeout = 30`
   - Apply the configuration cleanly (`sysctl --system` or `sysctl -p /etc/sysctl.d/99-lt-m11-tuning.conf`) so **both** the persistent file and the live kernel values match.

4. **Host Safety**
   - Keep SELinux in **`Enforcing`** mode.

## Tool Palette (No Copy-Paste Solution)

- Loop mounts & storage inspection: `mount -o loop`, `mountpoint -q`, `df -h`, `df -i`, `du -sh`
- Open-file & service inspection: `systemctl enable --now`, `systemctl status`, `find /proc/[0-9]*/fd ...`, `ps -fp`
- Persistent kernel tuning: `/etc/sysctl.d/99-lt-m11-tuning.conf`, `sysctl --system`, `sysctl -n`
- Verification: `sudo lt-lab check 11-disk-inodes-openfiles-sysctl`
