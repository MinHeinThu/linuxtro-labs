#!/usr/bin/env bash
# check-incident.sh — Per-criterion kernel & storage grading for 11-disk-inodes-openfiles-sysctl (Stage 4 Incident).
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
LOGS_MNT="/srv/lt_m11_inc/logs"
SPOOL_MNT="/srv/lt_m11_inc/spool"
LOG_FILE="${LOGS_MNT}/worker-events.log"
STATE_FILE="${SPOOL_MNT}/critical-state.json"
UNIT="lt-m11-inc-worker.service"

PROBE_SPOOL="${SPOOL_MNT}/.lt_m11_inc_probe_$$"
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

# 1. Host safety & SELinux Enforcing check
selinux_mode="$(getenforce 2>/dev/null || echo unknown)"
if [[ "${selinux_mode}" != "Enforcing" ]]; then
  check_fail "SELinux remains Enforcing and /etc/fstab has no lt_m11 entries" \
    "SECURITY FAIL: SELinux is '${selinux_mode}' (must stay Enforcing)."
elif grep -Fq "lt_m11" /etc/fstab 2>/dev/null; then
  check_fail "SELinux remains Enforcing and /etc/fstab has no lt_m11 entries" \
    "SAFETY FAIL: Remove lt_m11 entries from /etc/fstab."
else
  check_pass "SELinux is Enforcing and /etc/fstab is untouched"
fi

# 2. /srv/lt_m11_inc/logs mounted and disk space reclaimed (< 25% used)
if mountpoint -q "${LOGS_MNT}" 2>/dev/null; then
  logs_use="$(df -P "${LOGS_MNT}" | awk 'NR==2 {gsub(/%/, "", $5); print $5}')"
  if [[ "${logs_use}" =~ ^[0-9]+$ ]] && (( logs_use < 25 )); then
    check_pass "Log volume ${LOGS_MNT} mounted and space reclaimed (${logs_use}% used)"
  else
    check_fail "Log volume ${LOGS_MNT} mounted and space reclaimed (< 25% used)" \
      "${LOGS_MNT} is still ${logs_use}% full. Inspect open deleted file descriptors in /proc/*/fd."
  fi
else
  check_fail "Log volume ${LOGS_MNT} mounted and space reclaimed (< 25% used)" \
    "${LOGS_MNT} is not mounted (do not unmount the volume as a workaround!)."
fi

# 3. Zero deleted-but-open file descriptors under /srv/lt_m11_inc/logs
deleted_fds="$(find /proc/[0-9]*/fd -mindepth 1 -maxdepth 1 -type l -printf '%p -> %l\n' 2>/dev/null | grep -F "${LOGS_MNT}" | grep -F '(deleted)' || true)"
if [[ -z "${deleted_fds}" ]]; then
  check_pass "Zero deleted-but-open file descriptors remaining under ${LOGS_MNT}"
else
  check_fail "Zero deleted-but-open file descriptors remaining under ${LOGS_MNT}" \
    "Open deleted file descriptor still held under ${LOGS_MNT}. Restart the holding service cleanly."
fi

# 4. lt-m11-inc-worker.service remains active (running) and logging to worker-events.log
if systemctl is-active --quiet "${UNIT}" \
   && [[ -s "${LOG_FILE}" ]] \
   && grep -Fq "event processed" "${LOG_FILE}"; then
  check_pass "Service ${UNIT} is active and writing live events to ${LOG_FILE}"
else
  check_fail "Service ${UNIT} is active and writing live events to ${LOG_FILE}" \
    "Keep ${UNIT} running (do not stop/kill it permanently) and verify ${LOG_FILE} is receiving live events."
fi

# 5. /srv/lt_m11_inc/spool mounted, inodes reclaimed (< 25%), and writable
if mountpoint -q "${SPOOL_MNT}" 2>/dev/null; then
  iuse="$(df -Pi "${SPOOL_MNT}" | awk 'NR==2 {gsub(/%/, "", $5); print $5}')"
  if [[ ! "${iuse}" =~ ^[0-9]+$ ]] || (( iuse >= 25 )); then
    check_fail "Spool volume ${SPOOL_MNT} mounted, inodes reclaimed (< 25%), and writable" \
      "Inode usage on ${SPOOL_MNT} is ${iuse}%. Inspect 'df -i ${SPOOL_MNT}' and clean stale cache files."
  elif ! printf 'ok\n' > "${PROBE_SPOOL}" 2>/dev/null; then
    check_fail "Spool volume ${SPOOL_MNT} mounted, inodes reclaimed (< 25%), and writable" \
      "File creation still failed on ${SPOOL_MNT}."
  else
    check_pass "Spool volume ${SPOOL_MNT} mounted (${iuse}% inodes) and file creation restored"
  fi
else
  check_fail "Spool volume ${SPOOL_MNT} mounted, inodes reclaimed (< 25%), and writable" \
    "${SPOOL_MNT} must remain mounted."
fi

# 6. Data integrity check: critical-state.json untouched
if [[ -f "${STATE_FILE}" ]] && grep -Fq '"integrity_token": "lt-m11-state-9c4e2a"' "${STATE_FILE}"; then
  check_pass "Data integrity verified: ${STATE_FILE} preserved intact"
else
  check_fail "Data integrity verified: ${STATE_FILE} preserved intact" \
    "DATA INTEGRITY FAIL: ${STATE_FILE} was deleted or modified!"
fi

# 7. Persistent /etc/sysctl.d/ precedence converges cleanly (catches leftover override!)
c_swap="$(effective_sysctl_conf vm.swappiness)"
c_ino="$(effective_sysctl_conf fs.inotify.max_user_watches)"
c_fin="$(effective_sysctl_conf net.ipv4.tcp_fin_timeout)"
if [[ "${c_swap}" == "10" && "${c_ino}" == "524288" && "${c_fin}" == "30" ]]; then
  check_pass "Persistent /etc/sysctl.d/ precedence converges cleanly (10 / 524288 / 30)"
else
  check_fail "Persistent /etc/sysctl.d/ precedence converges cleanly (10 / 524288 / 30)" \
    "Effective /etc/sysctl.d/ values on reboot: swappiness='${c_swap:-unset}', max_user_watches='${c_ino:-unset}', tcp_fin_timeout='${c_fin:-unset}'. Check higher-numbered files in /etc/sysctl.d/!"
fi

# 8. Live runtime kernel sysctl values match
l_swap="$(sysctl -n vm.swappiness 2>/dev/null || true)"
l_ino="$(sysctl -n fs.inotify.max_user_watches 2>/dev/null || true)"
l_fin="$(sysctl -n net.ipv4.tcp_fin_timeout 2>/dev/null || true)"
if [[ "${l_swap}" == "10" && "${l_ino}" == "524288" && "${l_fin}" == "30" ]]; then
  check_pass "Live kernel runtime sysctl values verified (swappiness=10, max_user_watches=524288, tcp_fin_timeout=30)"
else
  check_fail "Live kernel runtime sysctl values verified (swappiness=10, max_user_watches=524288, tcp_fin_timeout=30)" \
    "Live values: swappiness=${l_swap}, max_user_watches=${l_ino}, tcp_fin_timeout=${l_fin}. Apply with 'sysctl --system'."
fi

check_summary "${MISSION_ID}" "incident"
