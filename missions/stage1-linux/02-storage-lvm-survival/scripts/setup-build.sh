#!/usr/bin/env bash
# Stage 2 setup: stage two isolated 350 MiB loop disks under /var/tmp/lt_m02_storage (never touches /dev/vda).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "${SCRIPT_DIR}/clean.sh" >/dev/null 2>&1 || true

WORK_DIR="/var/tmp/lt_m02_storage"
mkdir -p "${WORK_DIR}"

truncate -s 350M "${WORK_DIR}/disk1.img"
truncate -s 350M "${WORK_DIR}/disk2.img"

LOOP1="$(losetup -f --show "${WORK_DIR}/disk1.img")"
LOOP2="$(losetup -f --show "${WORK_DIR}/disk2.img")"
printf '%s\n' "${LOOP1}" > "${WORK_DIR}/loop1.dev"
printf '%s\n' "${LOOP2}" > "${WORK_DIR}/loop2.dev"

echo "Staged isolated lab block devices: ${LOOP1} (350M), ${LOOP2} (350M)"
