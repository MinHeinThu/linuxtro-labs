#!/usr/bin/env bash
# setup-build.sh — Stage 2 isolated loopback storage & sysctl setup for 11-disk-inodes-openfiles-sysctl.
# NEVER touches host disks (/dev/vda, /dev/sda), host /etc/fstab, or losetup -D.
set -euo pipefail

BASE_DIR="/srv/lt_m11"
LOGS_MNT="${BASE_DIR}/logs"
SPOOL_MNT="${BASE_DIR}/spool"
BIN_DIR="/srv/lt_m11_bin"
SPACE_IMG="/var/tmp/lt_m11_space.img"
INODES_IMG="/var/tmp/lt_m11_inodes.img"
UNIT_FILE="/etc/systemd/system/lt-m11-logwriter.service"
SYSCTL_FILE="/etc/sysctl.d/99-lt-m11-tuning.conf"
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

# Snapshot original host sysctl values once so clean.sh restores them cleanly.
if [[ ! -f "${ORIG_SYSCTL}" ]]; then
  {
    printf 'ORIG_SWAPPINESS=%s\n' "$(sysctl -n vm.swappiness)"
    printf 'ORIG_INOTIFY=%s\n' "$(sysctl -n fs.inotify.max_user_watches)"
    printf 'ORIG_FIN=%s\n' "$(sysctl -n net.ipv4.tcp_fin_timeout)"
  } > "${ORIG_SYSCTL}"
fi

# Clean previous Stage 2 state cleanly (mission-scoped only).
systemctl disable --now lt-m11-logwriter.service >/dev/null 2>&1 || true
rm -f -- "${UNIT_FILE}" "${SYSCTL_FILE}"
systemctl daemon-reload
systemctl reset-failed lt-m11-logwriter.service >/dev/null 2>&1 || true

unmount_and_detach "${LOGS_MNT}" "${SPACE_IMG}"
unmount_and_detach "${SPOOL_MNT}" "${INODES_IMG}"
rm -f -- "${SPACE_IMG}" "${INODES_IMG}"
rm -rf "${BASE_DIR}" "${BIN_DIR}"

# Restore default runtime sysctl baseline before learner tunes it.
# shellcheck source=/dev/null
source "${ORIG_SYSCTL}"
sysctl -w "vm.swappiness=${ORIG_SWAPPINESS}" >/dev/null 2>&1 || true
sysctl -w "fs.inotify.max_user_watches=${ORIG_INOTIFY}" >/dev/null 2>&1 || true
sysctl -w "net.ipv4.tcp_fin_timeout=${ORIG_FIN}" >/dev/null 2>&1 || true

mkdir -p "${LOGS_MNT}" "${SPOOL_MNT}" "${BIN_DIR}"

# 1. Create 64 MiB isolated ext4 image for logs (0% reserved blocks for clear df %).
dd if=/dev/zero of="${SPACE_IMG}" bs=1M count=64 status=none
mkfs.ext4 -q -F -m 0 -L lt_m11_logs "${SPACE_IMG}"

# 2. Create 16 MiB isolated ext4 image with limited inodes (~512) and seed keep-config.txt inside it.
dd if=/dev/zero of="${INODES_IMG}" bs=1M count=16 status=none
mkfs.ext4 -q -F -m 0 -N 512 -L lt_m11_spool "${INODES_IMG}"

SEED_MNT="$(mktemp -d /var/tmp/lt_m11_seed.XXXXXX)"
trap 'unmount_and_detach "${SEED_MNT}" "${INODES_IMG}"; rm -rf -- "${SEED_MNT}"' EXIT
mount -o loop "${INODES_IMG}" "${SEED_MNT}"
cat > "${SEED_MNT}/keep-config.txt" <<'EOF'
# Critical spool configuration — DO NOT DELETE
spool_policy=retain_config_v1
retention_hours=24
EOF
mkdir -p "${SEED_MNT}/orphans"
umount "${SEED_MNT}"
unmount_and_detach "${SEED_MNT}" "${INODES_IMG}"
rm -rf -- "${SEED_MNT}"
trap - EXIT

# 3. Install logwriter helper script & stopped systemd unit (learner mounts volumes & starts unit).
cat > "${BIN_DIR}/logwriter.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
LOG_PATH="/srv/lt_m11/logs/app-stream.log"
exec 3>> "${LOG_PATH}"
while true; do
  printf '%s INFO lt-m11-logwriter heartbeat ok\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >&3
  sleep 5
done
EOF
chmod 0755 "${BIN_DIR}/logwriter.sh"

cat > "${UNIT_FILE}" <<'EOF'
[Unit]
Description=Linuxtro Mission 11 Isolated Log Writer Service
After=local-fs.target

[Service]
Type=simple
ExecStart=/usr/bin/bash /srv/lt_m11_bin/logwriter.sh
Restart=on-failure
RestartSec=2

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
printf 'Stage 2 workspace ready: images at %s and %s, mountpoints under %s\n' "${SPACE_IMG}" "${INODES_IMG}" "${BASE_DIR}"
