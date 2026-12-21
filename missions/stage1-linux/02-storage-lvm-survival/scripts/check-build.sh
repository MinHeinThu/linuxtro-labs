#!/usr/bin/env bash
# Stage 2/3 verification for 02-storage-lvm-survival.
set -euo pipefail
# shellcheck source=../../../../cli/lib/grading.sh
source "${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh"

MOUNTPOINT="/srv/lt_appdata"
UNIT="srv-lt_appdata.mount"
VG="vg_lt_app"
LV="lv_lt_data"
CHECKSUM_FILE="/var/lib/lt-lab/m02_orders.sha256"

# 1. VG exists with >= 2 PVs
pv_count="$(vgs --noheadings -o pv_count "${VG}" 2>/dev/null | tr -d '[:space:]' || echo 0)"
if [[ "${pv_count}" =~ ^[0-9]+$ ]] && (( pv_count >= 2 )); then
  check_pass "Volume Group '${VG}' exists with ${pv_count} Physical Volumes"
else
  check_fail "Volume Group '${VG}' missing or has fewer than 2 PVs (found: ${pv_count})" "Run 'sudo pvs' and 'sudo vgs' after initializing both mission loop devices"
fi

# 2. LV exists with size >= 300 MiB
lv_mib="$(lvs --noheadings --units m --nosuffix -o lv_size "${VG}/${LV}" 2>/dev/null | awk '{printf "%d", $1}' || echo 0)"
if [[ "${lv_mib}" =~ ^[0-9]+$ ]] && (( lv_mib >= 300 )); then
  check_pass "Logical Volume '${VG}/${LV}' exists (${lv_mib} MiB)"
else
  check_fail "Logical Volume '${VG}/${LV}' missing or smaller than 300 MiB" "Create lv_lt_data (-L 320M) inside vg_lt_app"
fi

# 3. Mounted at /srv/lt_appdata from vg_lt_app-lv_lt_data as xfs
mnt_source="$(findmnt -n -o SOURCE "${MOUNTPOINT}" 2>/dev/null || true)"
mnt_fstype="$(findmnt -n -o FSTYPE "${MOUNTPOINT}" 2>/dev/null || true)"
if [[ "${mnt_source}" == *"${VG}-${LV}"* && "${mnt_fstype}" == "xfs" ]]; then
  check_pass "${MOUNTPOINT} is mounted from ${mnt_source} (fstype: xfs)"
else
  check_fail "${MOUNTPOINT} is not mounted from ${VG}/${LV} as xfs (source='${mnt_source:-none}', fstype='${mnt_fstype:-none}')" "Check 'findmnt ${MOUNTPOINT}' and 'systemctl status ${UNIT}'"
fi

# 4. Systemd mount unit active and enabled
if systemctl is-active --quiet "${UNIT}" && systemctl is-enabled --quiet "${UNIT}" 2>/dev/null; then
  check_pass "Persistent mount unit '${UNIT}' is active and enabled"
else
  check_fail "Mount unit '${UNIT}' is not both active and enabled" "Verify /etc/systemd/system/${UNIT}, run daemon-reload, and enable --now ${UNIT}"
fi

# 5. Data file intact (checksum match after break, or seed check in build)
if [[ -f "${CHECKSUM_FILE}" ]]; then
  expected_sha="$(cat "${CHECKSUM_FILE}")"
  actual_sha="$(sha256sum "${MOUNTPOINT}/orders.db" 2>/dev/null | awk '{print $1}' || true)"
  if [[ -n "${actual_sha}" && "${actual_sha}" == "${expected_sha}" ]]; then
    check_pass "Existing data ${MOUNTPOINT}/orders.db intact (sha256 verified)"
  else
    check_fail "Data integrity check failed for ${MOUNTPOINT}/orders.db" "Mount the original volume without reformatting so existing orders.db is preserved"
  fi
else
  if [[ -f "${MOUNTPOINT}/orders.db" ]] && grep -q 'ORDER_SEED_V1' "${MOUNTPOINT}/orders.db"; then
    check_pass "Seed data ${MOUNTPOINT}/orders.db present with ORDER_SEED_V1"
  else
    check_fail "Missing ${MOUNTPOINT}/orders.db containing ORDER_SEED_V1" "Create ${MOUNTPOINT}/orders.db with ORDER_SEED_V1 after mounting"
  fi
fi

check_summary "02-storage-lvm-survival" "build"
