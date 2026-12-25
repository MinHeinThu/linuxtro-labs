#!/usr/bin/env bash
set -euo pipefail

rm -rf \
  /srv/lt_forensics \
  /srv/lt_forensics_inc \
  /var/tmp/lt_forensics_meta

printf 'Cleaned 07-cli-log-forensics workspaces cleanly.\n'
