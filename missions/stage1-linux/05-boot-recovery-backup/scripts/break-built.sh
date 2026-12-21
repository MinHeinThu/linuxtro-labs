#!/usr/bin/env bash
# Stage 3: Silently corrupt live ledger.csv (forces restore from learner's backup) and disable timer.
set -euo pipefail

printf 'CORRUPTED_BY_OPERATOR_MISTAKE\n' > /srv/lt_ledger/ledger.csv
chmod 0644 /srv/lt_ledger/secret.key 2>/dev/null || true
systemctl stop lt-backup.timer >/dev/null 2>&1 || true
systemctl disable lt-backup.timer >/dev/null 2>&1 || true
