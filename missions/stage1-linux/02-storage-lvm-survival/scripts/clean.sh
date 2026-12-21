#!/usr/bin/env bash
# Clean teardown for 02-storage-lvm-survival — detaches ONLY tracked mission loop devices.
set -euo pipefail

WORK_DIR="/var/tmp/lt_m02_storage"
MOUNTPOINT="/srv/lt_appdata"
UNIT_FILE="/etc/systemd/system/srv-lt_appdata.mount"
CHECKSUM_FILE="/var/lib/lt-lab/m02_orders.sha256"

systemctl stop srv-lt_appdata.mount >/dev/null 2>&1 || true
systemctl disable srv-lt_appdata.mount >/dev/null 2>&1 || true
umount "${MOUNTPOINT}" >/dev/null 2>&1 || true
rm -f "${UNIT_FILE}"
systemctl daemon-reload >/dev/null 2>&1 || true
systemctl reset-failed srv-lt_appdata.mount >/dev/null 2>&1 || true

lvremove -f vg_lt_app/lv_lt_data >/dev/null 2>&1 || true
vgremove -f vg_lt_app >/dev/null 2>&1 || true

for img in "${WORK_DIR}/disk1.img" "${WORK_DIR}/disk2.img"; do
  if [[ -f "${img}" ]]; then
    while IFS= read -r dev; do
      [[ -n "${dev}" ]] || continue
      pvremove -ff -y "${dev}" >/dev/null 2>&1 || true
      lvmdevices --deldev "${dev}" >/dev/null 2>&1 || true
      losetup -d "${dev}" >/dev/null 2>&1 || true
    done < <(losetup -j "${img}" 2>/dev/null | cut -d: -f1)
  fi
done

rm -rf "${WORK_DIR}" "${MOUNTPOINT}" "${CHECKSUM_FILE}"
