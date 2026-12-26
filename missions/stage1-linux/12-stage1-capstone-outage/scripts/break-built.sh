#!/usr/bin/env bash
# break-built.sh — Stage 3: inject simultaneous 5-layer regressions into learner's Stage 2 capstone stack.
set -euo pipefail

DATA_MNT="/srv/lt_cap/data"
HC_SCRIPT="/srv/lt_cap/bin/cap-healthcheck.sh"
REPORT="/srv/lt_cap/reports/health-status.txt"

if ! lvs vg_ltcap/lv_ltcap_data >/dev/null 2>&1 || [[ ! -f "${HC_SCRIPT}" ]]; then
  printf 'ERROR: Stage 2 Capstone build not found. Complete Stage 2 Build before running break.\n' >&2
  exit 1
fi

# 1. Layer 2: Stop backend API service.
systemctl stop lt-cap-api.service >/dev/null 2>&1 || true

# 2. Layer 1: Unmount and deactivate LVM volume.
if mountpoint -q "${DATA_MNT}" 2>/dev/null; then
  umount "${DATA_MNT}"
fi
lvchange -an vg_ltcap/lv_ltcap_data

# 3. Layer 3: Break SELinux file context on static index and turn off httpd_can_network_connect.
if [[ -f /srv/lt_cap/www/index.html ]]; then
  chcon -t admin_home_t /srv/lt_cap/www/index.html 2>/dev/null || true
fi
setsebool -P httpd_can_network_connect off >/dev/null 2>&1 || true

# 4. Layer 4: Remove 8088/tcp from firewalld.
if systemctl is-active --quiet firewalld 2>/dev/null; then
  firewall-cmd --permanent --remove-port=8088/tcp >/dev/null 2>&1 || true
  firewall-cmd --reload >/dev/null 2>&1 || true
fi

# 5. Layer 5: Break healthcheck script permissions & clear report + leak temp dir.
chmod 0666 "${HC_SCRIPT}"
rm -f -- "${REPORT}"
mkdir -p /var/tmp/lt_cap_tmp.leaked_break
