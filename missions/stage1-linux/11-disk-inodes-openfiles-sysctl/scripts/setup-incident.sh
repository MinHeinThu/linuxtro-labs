#!/usr/bin/env bash
# setup-incident.sh — Stage 4 Cold Incident setup for 11-disk-inodes-openfiles-sysctl.
# Plants ghost disk-full, 100% inode exhaustion, and /etc/sysctl.d/ last-file-wins override on isolated volumes.
set -euo pipefail

INC_BASE="/srv/lt_m11_inc"
LOGS_MNT="${INC_BASE}/logs"
SPOOL_MNT="${INC_BASE}/spool"
BIN_DIR="/srv/lt_m11_inc_bin"
SPACE_IMG="/var/tmp/lt_m11_inc_space.img"
INODES_IMG="/var/tmp/lt_m11_inc_inodes.img"
UNIT_FILE="/etc/systemd/system/lt-m11-inc-worker.service"
SYSCTL_GOOD="/etc/sysctl.d/50-lt-m11-inc.conf"
SYSCTL_BAD="/etc/sysctl.d/99-lt-m11-override.conf"
ORIG_SYSCTL="/var/tmp/lt_m11_sysctl_orig.env"

unmount_and_detach() {
  local mnt="$1"
  local img="$2"
  if mountpoint -q "${mnt}" 2>/dev/null; then
    umount "${mnt}" 2>/dev/null || umount -l "${mnt}" 2>/dev/null || true
  fi
  if [[ -f "${img}" ]]; then
    local dev
    while IFS= read -r dev; do
      [[ -n "${dev}" ]] && losetup -d "${dev}" 2>/dev/null || true
    done < <(losetup -j "${img}" -O NAME --noheadings 2>/dev/null || true)
  fi
}

# Snapshot original host sysctl values once if not already recorded.
if [[ ! -f "${ORIG_SYSCTL}" ]]; then
  {
    printf 'ORIG_SWAPPINESS=%s\n' "$(sysctl -n vm.swappiness)"
    printf 'ORIG_INOTIFY=%s\n' "$(sysctl -n fs.inotify.max_user_watches)"
    printf 'ORIG_FIN=%s\n' "$(sysctl -n net.ipv4.tcp_fin_timeout)"
  } > "${ORIG_SYSCTL}"
fi

# Clean previous Stage 4 incident state cleanly (and remove Stage 2 sysctl file if present so precedence is clear).
systemctl disable --now lt-m11-inc-worker.service >/dev/null 2>&1 || true
rm -f -- "${UNIT_FILE}" "${SYSCTL_GOOD}" "${SYSCTL_BAD}" /etc/sysctl.d/99-lt-m11-tuning.conf
systemctl daemon-reload
systemctl reset-failed lt-m11-inc-worker.service >/dev/null 2>&1 || true

unmount_and_detach "${LOGS_MNT}" "${SPACE_IMG}"
unmount_and_detach "${SPOOL_MNT}" "${INODES_IMG}"
rm -f -- "${SPACE_IMG}" "${INODES_IMG}"
rm -rf "${INC_BASE}" "${BIN_DIR}"

mkdir -p "${LOGS_MNT}" "${SPOOL_MNT}" "${BIN_DIR}"

# 1. Create & mount 64 MiB isolated ext4 log volume + plant ghost disk-full via deleted-but-open fd!
dd if=/dev/zero of="${SPACE_IMG}" bs=1M count=64 status=none
mkfs.ext4 -q -F -m 0 -L lt_m11_inc_log "${SPACE_IMG}"
mount -o loop "${SPACE_IMG}" "${LOGS_MNT}"

cat > "${BIN_DIR}/inc-worker.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
LOG_PATH="/srv/lt_m11_inc/logs/worker-events.log"
exec 3>> "${LOG_PATH}"
while true; do
  printf '%s INFO lt-m11-inc-worker event processed\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >&3
  sleep 5
done
EOF
chmod 0755 "${BIN_DIR}/inc-worker.sh"

cat > "${UNIT_FILE}" <<'EOF'
[Unit]
Description=Linuxtro Mission 11 Incident Worker Service
After=local-fs.target

[Service]
Type=simple
ExecStart=/usr/bin/bash /srv/lt_m11_inc_bin/inc-worker.sh
Restart=on-failure
RestartSec=2

[Install]
WantedBy=multi-user.target
EOF

# Pre-allocate 54 MiB into worker-events.log, start worker so it opens fd 3, then unlink!
dd if=/dev/zero of="${LOGS_MNT}/worker-events.log" bs=1M count=54 status=none
systemctl daemon-reload
systemctl enable --now lt-m11-inc-worker.service

for _ in $(seq 1 20); do
  if find /proc/[0-9]*/fd -mindepth 1 -maxdepth 1 -type l -printf '%l\n' 2>/dev/null | grep -Fqx "${LOGS_MNT}/worker-events.log"; then
    break
  fi
  sleep 0.2
done
rm -f -- "${LOGS_MNT}/worker-events.log"

# 2. Create & mount 16 MiB limited-inode ext4 spool volume + exhaust 100% of inodes!
dd if=/dev/zero of="${INODES_IMG}" bs=1M count=16 status=none
mkfs.ext4 -q -F -m 0 -N 512 -L lt_m11_inc_spl "${INODES_IMG}"
mount -o loop "${INODES_IMG}" "${SPOOL_MNT}"

cat > "${SPOOL_MNT}/critical-state.json" <<'EOF'
{
  "cluster": "prod-eu-01",
  "checkpoint_epoch": 1798243200,
  "integrity_token": "lt-m11-state-9c4e2a"
}
EOF
mkdir -p "${SPOOL_MNT}/cache"
for i in $(seq -w 1 550); do
  : > "${SPOOL_MNT}/cache/stale-${i}.sess" 2>/dev/null || break
done

# 3. Plant /etc/sysctl.d/ last-file-wins precedence trap!
cat > "${SYSCTL_GOOD}" <<'EOF'
# Team production baseline tuning
vm.swappiness = 10
fs.inotify.max_user_watches = 524288
net.ipv4.tcp_fin_timeout = 30
EOF

cat > "${SYSCTL_BAD}" <<'EOF'
# Legacy cloud image defaults (loaded LAST -> overrides 50-lt-m11-inc.conf!)
vm.swappiness = 60
fs.inotify.max_user_watches = 8192
net.ipv4.tcp_fin_timeout = 60
EOF

sysctl --system >/dev/null 2>&1 || true

printf 'Incident environment ready under %s (host root disk and /etc/fstab untouched).\n' "${INC_BASE}"
