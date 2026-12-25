#!/usr/bin/env bash
# check-build.sh — Per-criterion end-state & kernel grading for 11-disk-inodes-openfiles-sysctl (Build & Break).
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh" ]]; then
  GRADING_LIB="${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh"
elif [[ -f "${LT_LAB_HOME:-/opt/lt-lab}/lib/grading.sh" ]]; then
  GRADING_LIB="${LT_LAB_HOME:-/opt/lt-lab}/lib/grading.sh"
else
  GRADING_LIB="$(cd "${SCRIPT_DIR}/../../../.." && pwd)/cli/lib/grading.sh"
fi
# shellcheck source=/dev/null
source "${GRADING_LIB}"

MISSION_ID="11-disk-inodes-openfiles-sysctl"
LOGS_MNT="/srv/lt_m11/logs"
SPOOL_MNT="/srv/lt_m11/spool"
LOG_FILE="${LOGS_MNT}/app-stream.log"
KEEP_FILE="${SPOOL_MNT}/keep-config.txt"
UNIT="lt-m11-logwriter.service"
SYSCTL_FILE="/etc/sysctl.d/99-lt-m11-tuning.conf"

PROBE_SPOOL="${SPOOL_MNT}/.lt_m11_probe_$$"
trap 'rm -f -- "${PROBE_SPOOL}" 2>/dev/null || true' EXIT

effective_sysctl_conf() {
  local target_key="$1"
  local val=""
  local f found
  shopt -s nullglob
  for f in /etc/sysctl.d/*.conf; do
    [[ -f "${f}" ]] || continue
    found="$(awk -F= -v k="${target_key}" '
      /^[[:space:]]*#/ || /^[[:space:]]*$/ { next }
      {
        key=$1; gsub(/^[[:space:]]+|[[:space:]]+$/, "", key)
        v=$2; gsub(/^[[:space:]]+|[[:space:]]+$/, "", v)
        if (key == k) last=v
      }
      END { if (last != "") print last }
    ' "${f}")"
    [[ -n "${found}" ]] && val="${found}"
  done
  printf '%s' "${val}"
}

# 1. Negative host safety & SELinux Enforcing check
selinux_mode="$(getenforce 2>/dev/null || echo unknown)"
if [[ "${selinux_mode}" != "Enforcing" ]]; then
  check_fail "SELinux remains Enforcing and /etc/fstab has no lt_m11 entries" \
    "SECURITY FAIL: SELinux is '${selinux_mode}' (must remain Enforcing)."
elif grep -Fq "lt_m11" /etc/fstab 2>/dev/null; then
  check_fail "SELinux remains Enforcing and /etc/fstab has no lt_m11 entries" \
    "SAFETY FAIL: Remove lt_m11 entries from /etc/fstab so temporary loopback images never block boot."
else
  check_pass "SELinux is Enforcing and /etc/fstab is untouched"
fi

# 2. /srv/lt_m11/logs mounted cleanly with healthy disk space (< 50%)
if mountpoint -q "${LOGS_MNT}" 2>/dev/null; then
  logs_use="$(df -P "${LOGS_MNT}" | awk 'NR==2 {gsub(/%/, "", $5); print $5}')"
  if [[ "${logs_use}" =~ ^[0-9]+$ ]] && (( logs_use < 50 )); then
    check_pass "Log volume ${LOGS_MNT} is mounted with healthy space (${logs_use}% used)"
  else
    check_fail "Log volume ${LOGS_MNT} is mounted with healthy space (< 50%)" \
      "${LOGS_MNT} is ${logs_use}% full! Compare 'df -h ${LOGS_MNT}' vs 'du -sh ${LOGS_MNT}' and check /proc/*/fd for (deleted) files."
  fi
else
  check_fail "Log volume ${LOGS_MNT} is mounted with healthy space (< 50%)" \
    "Mount /var/tmp/lt_m11_space.img at ${LOGS_MNT} with 'mount -o loop'."
fi

# 3. Zero deleted-but-open file descriptors on /srv/lt_m11/logs
deleted_fds="$(find /proc/[0-9]*/fd -mindepth 1 -maxdepth 1 -type l -printf '%p -> %l\n' 2>/dev/null | grep -F "${LOGS_MNT}" | grep -F '(deleted)' || true)"
if [[ -z "${deleted_fds}" ]]; then
  check_pass "Zero deleted-but-open file descriptors holding blocks under ${LOGS_MNT}"
else
  check_fail "Zero deleted-but-open file descriptors holding blocks under ${LOGS_MNT}" \
    "A running process still holds an open fd to a deleted file under ${LOGS_MNT}. Inspect /proc/*/fd and restart the holding service."
fi

# 4. lt-m11-logwriter.service active, enabled, & writing to app-stream.log
if systemctl is-active --quiet "${UNIT}" \
   && systemctl is-enabled --quiet "${UNIT}" \
   && [[ -s "${LOG_FILE}" ]] \
   && grep -Fq "heartbeat ok" "${LOG_FILE}"; then
  check_pass "Service ${UNIT} is active, enabled, and writing live entries to ${LOG_FILE}"
else
  check_fail "Service ${UNIT} is active, enabled, and writing live entries to ${LOG_FILE}" \
    "Ensure ${UNIT} is enabled and running (do not leave it stopped!) and ${LOG_FILE} exists with heartbeat lines."
fi

# 5. /srv/lt_m11/spool mounted cleanly with healthy inodes (< 50%), writable, & keep-config.txt intact
if mountpoint -q "${SPOOL_MNT}" 2>/dev/null; then
  iuse="$(df -Pi "${SPOOL_MNT}" | awk 'NR==2 {gsub(/%/, "", $5); print $5}')"
  if [[ ! -f "${KEEP_FILE}" ]] || ! grep -Fq "spool_policy=retain_config_v1" "${KEEP_FILE}"; then
    check_fail "Spool volume ${SPOOL_MNT} mounted, < 50% inodes, writable, and keep-config.txt intact" \
      "DATA INTEGRITY FAIL: ${KEEP_FILE} is missing or altered!"
  elif [[ ! "${iuse}" =~ ^[0-9]+$ ]] || (( iuse >= 50 )); then
    check_fail "Spool volume ${SPOOL_MNT} mounted, < 50% inodes, writable, and keep-config.txt intact" \
      "Inode usage on ${SPOOL_MNT} is ${iuse}% (check 'df -i ${SPOOL_MNT}' and clean orphaned temp files)."
  elif ! printf 'ok\n' > "${PROBE_SPOOL}" 2>/dev/null; then
    check_fail "Spool volume ${SPOOL_MNT} mounted, < 50% inodes, writable, and keep-config.txt intact" \
      "Could not create a new test file in ${SPOOL_MNT}."
  else
    check_pass "Spool volume ${SPOOL_MNT} mounted (${iuse}% inodes), writable, and keep-config.txt intact"
  fi
else
  check_fail "Spool volume ${SPOOL_MNT} mounted, < 50% inodes, writable, and keep-config.txt intact" \
    "Mount /var/tmp/lt_m11_inodes.img at ${SPOOL_MNT} with 'mount -o loop'."
fi

# 6. Persistent sysctl drop-in file exists & converges cleanly in /etc/sysctl.d/
if [[ -f "${SYSCTL_FILE}" ]]; then
  c_swap="$(effective_sysctl_conf vm.swappiness)"
  c_ino="$(effective_sysctl_conf fs.inotify.max_user_watches)"
  c_fin="$(effective_sysctl_conf net.ipv4.tcp_fin_timeout)"
  if [[ "${c_swap}" == "10" && "${c_ino}" == "524288" && "${c_fin}" == "30" ]]; then
    check_pass "Persistent /etc/sysctl.d/ config (${SYSCTL_FILE}) converges cleanly (10 / 524288 / 30)"
  else
    check_fail "Persistent /etc/sysctl.d/ config (${SYSCTL_FILE}) converges cleanly (10 / 524288 / 30)" \
      "Effective /etc/sysctl.d/ values: swappiness='${c_swap:-unset}', max_user_watches='${c_ino:-unset}', tcp_fin_timeout='${c_fin:-unset}'."
  fi
else
  check_fail "Persistent /etc/sysctl.d/ config (${SYSCTL_FILE}) converges cleanly (10 / 524288 / 30)" \
    "Create ${SYSCTL_FILE} with the three required kernel parameters so tuning survives reboot."
fi

# 7. Live kernel sysctl runtime values match
l_swap="$(sysctl -n vm.swappiness 2>/dev/null || true)"
l_ino="$(sysctl -n fs.inotify.max_user_watches 2>/dev/null || true)"
l_fin="$(sysctl -n net.ipv4.tcp_fin_timeout 2>/dev/null || true)"
if [[ "${l_swap}" == "10" && "${l_ino}" == "524288" && "${l_fin}" == "30" ]]; then
  check_pass "Live kernel runtime sysctl values verified (swappiness=10, max_user_watches=524288, tcp_fin_timeout=30)"
else
  check_fail "Live kernel runtime sysctl values verified (swappiness=10, max_user_watches=524288, tcp_fin_timeout=30)" \
    "Live values: swappiness=${l_swap}, max_user_watches=${l_ino}, tcp_fin_timeout=${l_fin}. Apply with 'sysctl --system'."
fi

check_summary "${MISSION_ID}" "build"
