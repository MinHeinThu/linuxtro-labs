#!/usr/bin/env bash
# clean.sh — Idempotent cleanup for 09-users-sudo-acls (mission-scoped users, groups, sudoers, dirs only).
set -euo pipefail

rm -f -- /etc/sudoers.d/lt-ops-acl /etc/sudoers.d/lt-inc-deploy
rm -rf /srv/lt_acl /srv/lt_acl_inc
find /var/tmp -maxdepth 1 -name 'lt_acl_*' -exec rm -rf -- {} +

for u in lt_dev1 lt_dev2 lt_auditor lt_ops1 lt_inc_dev1 lt_inc_dev2 lt_inc_audit lt_inc_ops; do
  if id "${u}" >/dev/null 2>&1; then
    userdel "${u}" 2>/dev/null || true
  fi
done

for g in lt_devs lt_ops lt_dev1 lt_dev2 lt_auditor lt_ops1 \
         lt_inc_devs lt_inc_ops lt_inc_dev1 lt_inc_dev2 lt_inc_audit lt_inc_ops; do
  if getent group "${g}" >/dev/null 2>&1; then
    groupdel "${g}" 2>/dev/null || true
  fi
done
