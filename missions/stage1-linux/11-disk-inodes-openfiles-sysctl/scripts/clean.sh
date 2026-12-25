#!/usr/bin/env bash
# clean.sh — Idempotent cleanup for 11-disk-inodes-openfiles-sysctl.
# NEVER runs losetup -D or touches host disks / /etc/fstab.
set -euo pipefail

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

for unit in lt-m11-logwriter.service lt-m11-inc-worker.service; do
  systemctl disable --now "${unit}" >/dev/null 2>&1 || true
  rm -f -- "/etc/systemd/system/${unit}"
  systemctl reset-failed "${unit}" >/dev/null 2>&1 || true
done
systemctl daemon-reload

unmount_and_detach /srv/lt_m11/logs /var/tmp/lt_m11_space.img
unmount_and_detach /srv/lt_m11/spool /var/tmp/lt_m11_inodes.img
unmount_and_detach /srv/lt_m11_inc/logs /var/tmp/lt_m11_inc_space.img
unmount_and_detach /srv/lt_m11_inc/spool /var/tmp/lt_m11_inc_inodes.img

rm -rf /srv/lt_m11 /srv/lt_m11_bin /srv/lt_m11_inc /srv/lt_m11_inc_bin
rm -f -- /etc/sysctl.d/99-lt-m11-tuning.conf /etc/sysctl.d/50-lt-m11-inc.conf /etc/sysctl.d/99-lt-m11-override.conf

if [[ -f "${ORIG_SYSCTL}" ]]; then
  # shellcheck source=/dev/null
  source "${ORIG_SYSCTL}"
  [[ -n "${ORIG_SWAPPINESS:-}" ]] && sysctl -w "vm.swappiness=${ORIG_SWAPPINESS}" >/dev/null 2>&1 || true
  [[ -n "${ORIG_INOTIFY:-}" ]] && sysctl -w "fs.inotify.max_user_watches=${ORIG_INOTIFY}" >/dev/null 2>&1 || true
  [[ -n "${ORIG_FIN:-}" ]] && sysctl -w "net.ipv4.tcp_fin_timeout=${ORIG_FIN}" >/dev/null 2>&1 || true
fi

find /var/tmp -maxdepth 1 -name 'lt_m11_*' -exec rm -rf -- {} +
