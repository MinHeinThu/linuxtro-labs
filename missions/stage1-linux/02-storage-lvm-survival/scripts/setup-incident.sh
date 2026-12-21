#!/usr/bin/env bash
# Stage 4: Cold Incident — creates a populated 320M XFS LVM volume, records data checksum,
# unmounts it, and stages a broken srv-lt_appdata.mount with bad UUID and invalid option.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "${SCRIPT_DIR}/setup-build.sh" >/dev/null

WORK_DIR="/var/tmp/lt_m02_storage"
MOUNTPOINT="/srv/lt_appdata"
UNIT_FILE="/etc/systemd/system/srv-lt_appdata.mount"
CHECKSUM_FILE="/var/lib/lt-lab/m02_orders.sha256"

LOOP1="$(cat "${WORK_DIR}/loop1.dev")"
LOOP2="$(cat "${WORK_DIR}/loop2.dev")"

pvcreate -q -ff -y "${LOOP1}" "${LOOP2}" >/dev/null
vgcreate -q vg_lt_app "${LOOP1}" "${LOOP2}" >/dev/null
lvcreate -q -y -L 320M -n lv_lt_data vg_lt_app >/dev/null
mkfs.xfs -q /dev/vg_lt_app/lv_lt_data

mkdir -p "${MOUNTPOINT}" /var/lib/lt-lab
mount /dev/vg_lt_app/lv_lt_data "${MOUNTPOINT}"
cat <<'DBEOF' > "${MOUNTPOINT}/orders.db"
ORDER_SEED_V1
2026-12-21,ORD-1001,PAID,420.00
2026-12-21,ORD-1002,PAID,195.50
2026-12-21,ORD-1003,SHIPPED,88.00
DBEOF
sync
sha256sum "${MOUNTPOINT}/orders.db" | awk '{print $1}' > "${CHECKSUM_FILE}"
umount "${MOUNTPOINT}"

cat <<'MOUNTEOF' > "${UNIT_FILE}"
[Unit]
Description=Linuxtro App Data Volume

[Mount]
What=UUID=00000000-0000-0000-0000-000000000000
Where=/srv/lt_appdata
Type=xfs
Options=defaults,badopt

[Install]
WantedBy=multi-user.target
MOUNTEOF

systemctl daemon-reload
systemctl disable srv-lt_appdata.mount >/dev/null 2>&1 || true
systemctl start srv-lt_appdata.mount >/dev/null 2>&1 || true
