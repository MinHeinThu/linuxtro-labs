#!/usr/bin/env bash
# clean.sh — Idempotent cleanup for 12-stage1-capstone-outage.
# NEVER runs losetup -D, NEVER touches host disks, /etc/fstab, SSH port 22, or /etc/nginx/nginx.conf.
set -euo pipefail

cleanup_lvm_loop() {
  local mnt="$1" vg="$2" img="$3"
  if mountpoint -q "${mnt}" 2>/dev/null; then
    umount "${mnt}" 2>/dev/null || umount -l "${mnt}" 2>/dev/null || true
  fi
  if vgs "${vg}" >/dev/null 2>&1; then
    vgchange -an "${vg}" >/dev/null 2>&1 || true
    vgremove -f "${vg}" >/dev/null 2>&1 || true
  fi
  if [[ -f "${img}" ]]; then
    local dev
    while IFS= read -r dev; do
      [[ -n "${dev}" ]] || continue
      pvremove -ff -y "${dev}" >/dev/null 2>&1 || true
      if command -v lvmdevices >/dev/null 2>&1; then
        lvmdevices --deldev "${dev}" >/dev/null 2>&1 || true
      fi
      losetup -d "${dev}" 2>/dev/null || true
    done < <(losetup -j "${img}" -O NAME --noheadings 2>/dev/null || true)
  fi
}

for unit in lt-cap-api.service lt-cap-inc-api.service; do
  systemctl disable --now "${unit}" >/dev/null 2>&1 || true
  rm -f -- "/etc/systemd/system/${unit}"
  systemctl reset-failed "${unit}" >/dev/null 2>&1 || true
done
systemctl daemon-reload

rm -f -- /etc/nginx/conf.d/lt-cap.conf /etc/nginx/conf.d/lt-cap-inc.conf
if systemctl is-active --quiet nginx 2>/dev/null; then
  nginx -t >/dev/null 2>&1 && systemctl reload nginx >/dev/null 2>&1 || true
fi

cleanup_lvm_loop /srv/lt_cap/data vg_ltcap /var/tmp/lt_cap_pv.img
cleanup_lvm_loop /srv/lt_cap_inc/data vg_ltcap_inc /var/tmp/lt_cap_inc_pv.img

rm -rf /srv/lt_cap /srv/lt_cap_inc
find /var/tmp -maxdepth 1 -name 'lt_cap_*' -exec rm -rf -- {} +

for u in lt_cap_svc lt_cap_inc_svc; do
  if id "${u}" >/dev/null 2>&1; then
    userdel "${u}" 2>/dev/null || true
  fi
  if getent group "${u}" >/dev/null 2>&1; then
    groupdel "${u}" 2>/dev/null || true
  fi
done

if command -v semanage >/dev/null 2>&1; then
  for p in 8088 8089; do
    if semanage port -l -C 2>/dev/null | grep -Eq "http_port_t.*(^|[^0-9])${p}([^0-9]|$)"; then
      semanage port -d -t http_port_t -p tcp "${p}" 2>/dev/null || true
    fi
  done
  for pattern in '/srv/lt_cap/www(/.*)?' '/srv/lt_cap_inc/www(/.*)?'; do
    if semanage fcontext -l -C 2>/dev/null | grep -Fq "${pattern}"; then
      semanage fcontext -d "${pattern}" 2>/dev/null || true
    fi
  done
fi

if systemctl is-active --quiet firewalld 2>/dev/null; then
  for p in 8088/tcp 8089/tcp 18080/tcp 18081/tcp; do
    firewall-cmd --permanent --remove-port="${p}" >/dev/null 2>&1 || true
  done
  firewall-cmd --reload >/dev/null 2>&1 || true
fi
