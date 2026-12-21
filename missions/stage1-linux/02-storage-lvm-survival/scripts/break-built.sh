#!/usr/bin/env bash
# Stage 3: Silently break the learner's working srv-lt_appdata.mount while preserving data checksum.
set -euo pipefail

MOUNTPOINT="/srv/lt_appdata"
UNIT_FILE="/etc/systemd/system/srv-lt_appdata.mount"
CHECKSUM_FILE="/var/lib/lt-lab/m02_orders.sha256"

mkdir -p /var/lib/lt-lab
if [[ -f "${MOUNTPOINT}/orders.db" ]]; then
  sha256sum "${MOUNTPOINT}/orders.db" | awk '{print $1}' > "${CHECKSUM_FILE}"
fi

systemctl stop srv-lt_appdata.mount >/dev/null 2>&1 || true
umount "${MOUNTPOINT}" >/dev/null 2>&1 || true
systemctl disable srv-lt_appdata.mount >/dev/null 2>&1 || true

if [[ -f "${UNIT_FILE}" ]]; then
  sed -i 's|^What=.*|What=/dev/vg_lt_app/lv_wrong_volume|' "${UNIT_FILE}"
fi

systemctl daemon-reload
systemctl start srv-lt_appdata.mount >/dev/null 2>&1 || true
