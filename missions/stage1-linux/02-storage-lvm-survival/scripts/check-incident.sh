#!/usr/bin/env bash
# Stage 4 Cold Incident verification — mount, sha256 data integrity, LV size, AND XFS filesystem size.
set -euo pipefail
# shellcheck source=../../../../cli/lib/grading.sh
source "${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh"

MOUNTPOINT="/srv/lt_appdata"
UNIT="srv-lt_appdata.mount"
VG="vg_lt_app"
LV="lv_lt_data"
CHECKSUM_FILE="/var/lib/lt-lab/m02_orders.sha256"

# 1. Mounted from vg_lt_app/lv_lt_data as XFS
mnt_source="$(findmnt -n -o SOURCE "${MOUNTPOINT}" 2>/dev/null || true)"
mnt_fstype="$(findmnt -n -o FSTYPE "${MOUNTPOINT}" 2>/dev/null || true)"
if [[ "${mnt_source}" == *"${VG}-${LV}"* && "${mnt_fstype}" == "xfs" ]]; then
  check_pass "${MOUNTPOINT} mounted from ${mnt_source} (xfs)"
else
  check_fail "${MOUNTPOINT} is not mounted from ${VG}/${LV} as xfs" "Check 'systemctl status ${UNIT}', 'journalctl -u ${UNIT}', and 'sudo blkid'"
fi

# 2. Zero data loss (sha256 verified)
if [[ -f "${CHECKSUM_FILE}" && -f "${MOUNTPOINT}/orders.db" ]]; then
  expected_sha="$(cat "${CHECKSUM_FILE}")"
  actual_sha="$(sha256sum "${MOUNTPOINT}/orders.db" | awk '{print $1}')"
  if [[ "${actual_sha}" == "${expected_sha}" ]]; then
    check_pass "Zero data loss: ${MOUNTPOINT}/orders.db checksum verified"
  else
    check_fail "Data mismatch in ${MOUNTPOINT}/orders.db (original data altered or reformatted)" "Original orders.db must be preserved intact — never run mkfs on existing data"
  fi
else
  check_fail "${MOUNTPOINT}/orders.db not accessible" "Mount the existing volume first"
fi

# 3. Logical Volume expanded >= 500 MiB
lv_mib="$(lvs --noheadings --units m --nosuffix -o lv_size "${VG}/${LV}" 2>/dev/null | awk '{printf "%d", $1}' || echo 0)"
if [[ "${lv_mib}" =~ ^[0-9]+$ ]] && (( lv_mib >= 500 )); then
  check_pass "Logical Volume ${VG}/${LV} expanded to ${lv_mib} MiB (>= 500 MiB)"
else
  check_fail "Logical Volume ${VG}/${LV} is ${lv_mib} MiB (expected >= 500 MiB)" "Check free space with 'sudo vgs' and extend the LV with lvextend"
fi

# 4. Live XFS filesystem actually grown >= 480 MiB (catches lvextend without xfs_growfs!)
fs_mib="$(df -BM --output=size "${MOUNTPOINT}" 2>/dev/null | tail -n 1 | tr -dc '0-9' || echo 0)"
if [[ "${mnt_source}" == *"${VG}-${LV}"* && "${fs_mib}" =~ ^[0-9]+$ ]] && (( fs_mib >= 480 )); then
  check_pass "Mounted XFS filesystem size is ${fs_mib} MiB (>= 480 MiB)"
else
  check_fail "Mounted XFS filesystem size is ${fs_mib:-0} MiB (expected >= 480 MiB)" "Did you resize the filesystem itself (xfs_growfs ${MOUNTPOINT} or lvextend -r)?"
fi

# 5. Persistent mount unit active & enabled
if systemctl is-active --quiet "${UNIT}" && systemctl is-enabled --quiet "${UNIT}" 2>/dev/null; then
  check_pass "Mount unit '${UNIT}' is active and enabled for reboot persistence"
else
  check_fail "Mount unit '${UNIT}' is not both active and enabled" "Fix /etc/systemd/system/${UNIT}, run systemctl daemon-reload, and enable --now ${UNIT}"
fi

check_summary "02-storage-lvm-survival" "incident"
