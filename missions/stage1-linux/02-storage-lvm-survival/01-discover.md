# Stage 1 · Discover — Block Devices, LVM & Persistent Mounts

> Time: 10 minutes | Goal: Learn the 4 core storage inspection commands before touching disks or filesystems.

## Mental Model

Linux storage stacks in 4 layers from bottom to top:
1. **Block Device** (`/dev/vdb` or `/dev/loop0`) — raw disk bytes.
2. **LVM Physical Volume (PV) -> Volume Group (VG) -> Logical Volume (LV)** — flexible virtual partitions that can span multiple disks and grow online.
3. **Filesystem** (`XFS` or `ext4`) — organizes files, directories, and metadata inside the LV.
4. **Mountpoint** (`/srv/lt_appdata`) — attaches the filesystem to the directory tree; made persistent via `/etc/fstab` or a `systemd` `.mount` unit.

**Golden Rule:** Extending an LV (`lvextend`) only grows the container — you MUST also grow the filesystem (`xfs_growfs` or `lvextend -r`) or `df -h` will stay small. Never run `mkfs` on a volume containing live data!

## Atomic Inspection Commands (Run One by One on Your VM)

1. **See all block devices, filesystem types, UUIDs, and mountpoints:**
   ```bash
   lsblk -f
   ```
   - **What to read:** `NAME`, `FSTYPE` (`LVM2_member`, `xfs`), `UUID`, and `MOUNTPOINTS`.

2. **Check mounted filesystem sizes and free space:**
   ```bash
   df -hT
   ```
   - **What to read:** `Type` (`xfs`), `Size`, `Avail`, `Use%`, and `Mounted on`.

3. **Inspect exact mount source and mount options:**
   ```bash
   findmnt /
   ```
   - **What to read:** `TARGET`, `SOURCE`, `FSTYPE`, and `OPTIONS`.

4. **Inspect LVM layers (Physical Volumes, Volume Groups, Logical Volumes):**
   ```bash
   sudo pvs && sudo vgs && sudo lvs
   ```
   - **What to read:** `VFree` in `vgs` (how much unallocated space is available to grow an LV) and `LSize` in `lvs`.

When ready, start Stage 2 (Build):
  sudo lt-lab start 02-storage-lvm-survival
