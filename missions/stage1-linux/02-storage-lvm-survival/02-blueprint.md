# Stage 2 · Build From Blueprint — LVM + XFS Persistent Mount

## Scenario
Two isolated 350 MiB virtual block devices have been attached for this mission (backed by `/var/tmp/lt_m02_storage/disk1.img` and `disk2.img` — NEVER touch `/dev/vda`).
Find their active `/dev/loop*` device paths with `losetup -a` or `lsblk`.

Your job is to combine both disks into an LVM volume group, format an XFS logical volume, mount it persistently with a `systemd` mount unit, and store initial data.

## Acceptance Criteria (Build Spec)

1. **LVM Stack:**
   - Initialize both mission loop devices as Physical Volumes (`pvcreate`).
   - Create Volume Group `vg_lt_app` containing both PVs.
   - Create Logical Volume `lv_lt_data` of size `320M` inside `vg_lt_app`.
2. **XFS Filesystem:**
   - Format `/dev/vg_lt_app/lv_lt_data` as **XFS** (`mkfs.xfs`).
3. **Persistent Systemd Mount (`/etc/systemd/system/srv-lt_appdata.mount`):**
   - Create mountpoint directory `/srv/lt_appdata`.
   - Write `/etc/systemd/system/srv-lt_appdata.mount` (note: systemd requires the unit filename to match the escaped mount path `srv-lt_appdata.mount`).
   - Set `What=/dev/vg_lt_app/lv_lt_data` (or its `UUID=...`), `Where=/srv/lt_appdata`, `Type=xfs`, and `[Install] WantedBy=multi-user.target`.
   - Reload systemd, **enable** and **start** `srv-lt_appdata.mount`.
4. **Data Seed:**
   - Create `/srv/lt_appdata/orders.db` containing the line `ORDER_SEED_V1`.

## Tool Palette (No Copy-Paste Solution)
- Discover disks: `losetup -a`, `lsblk -f`, `blkid`
- LVM & XFS: `pvcreate`, `vgcreate`, `lvcreate`, `mkfs.xfs`, `pvs`, `vgs`, `lvs`
- Mount & Verify: `mkdir -p`, `systemctl daemon-reload`, `systemctl enable --now srv-lt_appdata.mount`, `findmnt /srv/lt_appdata`, `df -hT /srv/lt_appdata`
