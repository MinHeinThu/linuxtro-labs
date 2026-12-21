#!/usr/bin/env bash
# Stage 2 setup for 05-boot-recovery-backup.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "${SCRIPT_DIR}/clean.sh" >/dev/null 2>&1 || true

install -d -m 0755 /srv/lt_ledger /var/backups/lt_ledger /opt/lt-backup /etc/lt-backup /var/tmp/lt_m05_mnt

cat <<'CSVEOF' > /srv/lt_ledger/ledger.csv
tx_id,account,amount,status
TX-9001,ops-core,1500.00,SETTLED
TX-9002,infra-db,3200.50,SETTLED
TX-9003,edge-gw,740.00,SETTLED
CSVEOF

cat <<'INIEOF' > /srv/lt_ledger/config.ini
[ledger]
mode=production
retention_days=30
INIEOF

printf 'LEDGER_MASTER_KEY_DO_NOT_EXPOSE_2026\n' > /srv/lt_ledger/secret.key
chmod 0644 /srv/lt_ledger/ledger.csv /srv/lt_ledger/config.ini
chmod 0600 /srv/lt_ledger/secret.key

mkdir -p /var/lib/lt-lab
sha256sum /srv/lt_ledger/ledger.csv | awk '{print $1}' > /var/lib/lt-lab/m05_ledger.sha256
