#!/usr/bin/env bash
# clean.sh — Idempotent cleanup for 08-bash-ops-scripting (mission-scoped paths only).
set -euo pipefail

rm -rf /srv/lt_bashops
find /var/tmp -maxdepth 1 \
  \( -name 'lt_bashops_tmp.*' \
     -o -name 'lt_bashops_inc_tmp.*' \
     -o -name 'lt_bashops_check.*' \
     -o -name 'lt_bashops_seed.*' \
     -o -name 'lt_bashops_break.*' \
     -o -name 'lt_bashops_bseed.*' \
     -o -name 'lt_bashops_inc.lock' \) \
  -exec rm -rf -- {} +
