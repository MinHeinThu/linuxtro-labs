#!/usr/bin/env bash
# break-built.sh — Stage 3: inject ghost disk-full, inode exhaustion, and sysctl drift into Stage 2 build.
set -euo pipefail

LOGS_MNT="/srv/lt_m11/logs"
SPOOL_MNT="/srv/lt_m11/spool"
LOG_FILE="${LOGS_MNT}/app-stream.log"
UNIT="lt-m11-logwriter.service"
SYSCTL_FILE="/etc/sysctl.d/99-lt-m11-tuning.conf"

if ! mountpoint -q "${LOGS_MNT}" 2>/dev/null || ! mountpoint -q "${SPOOL_MNT}" 2>/dev/null; then
  printf 'ERROR: Stage 2 mounts not found. Complete Stage 2 Build before running break.\n' >&2
  exit 1
fi

# 1. Inject deleted-but-open 54 MiB log file (ghost disk-full!).
systemctl stop "${UNIT}" >/dev/null 2>&1 || true
dd if=/dev/zero of="${LOG_FILE}" bs=1M count=54 status=none
systemctl start "${UNIT}"

# Wait deterministically until logwriter opens fd on LOG_FILE before unlinking.
for _ in $(seq 1 20); do
  if find /proc/[0-9]*/fd -mindepth 1 -maxdepth 1 -type l -printf '%l\n' 2>/dev/null | grep -Fqx "${LOG_FILE}"; then
    break
  fi
  sleep 0.2
done
rm -f -- "${LOG_FILE}"

# 2. Exhaust 100% of inodes on /srv/lt_m11/spool while leaving keep-config.txt intact!
mkdir -p "${SPOOL_MNT}/orphans"
for i in $(seq -w 1 550); do
  : > "${SPOOL_MNT}/orphans/job-${i}.tmp" 2>/dev/null || break
done

# 3. Inject sysctl drift (comment out vm.swappiness and revert runtime to 60).
if [[ -f "${SYSCTL_FILE}" ]]; then
  TMP_S="$(mktemp /var/tmp/lt_m11_break.XXXXXX)"
  trap 'rm -f -- "${TMP_S}"' EXIT
  sed -E 's/^([[:space:]]*vm\.swappiness[[:space:]]*=.*)/# temp reset: \1/' "${SYSCTL_FILE}" > "${TMP_S}"
  cat "${TMP_S}" > "${SYSCTL_FILE}"
fi
sysctl -w vm.swappiness=60 >/dev/null 2>&1 || true
