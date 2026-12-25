#!/usr/bin/env bash
# setup-build.sh — Stage 2 workspace setup for 08-bash-ops-scripting.
set -euo pipefail

BASE_DIR="/srv/lt_bashops"
APP_DATA="${BASE_DIR}/app-data"
BACKUP_DIR="${BASE_DIR}/backups"
LOG_DIR="${BASE_DIR}/logs"
BIN_DIR="${BASE_DIR}/bin"

# Clean previous build artifacts only (mission-scoped paths).
rm -rf "${APP_DATA}" "${BACKUP_DIR}" "${LOG_DIR}" "${BIN_DIR}"
find /var/tmp -maxdepth 1 \( -name 'lt_bashops_tmp.*' -o -name 'lt_bashops_check.*' \) -exec rm -rf -- {} +

mkdir -p "${APP_DATA}/exports" "${BACKUP_DIR}" "${LOG_DIR}" "${BIN_DIR}"

# Seed realistic application data including filenames with spaces and punctuation.
cat > "${APP_DATA}/monthly report 2026.csv" <<'EOF'
month,region,uptime_pct,incidents
2026-01,us-east,99.98,1
2026-02,us-east,99.95,2
2026-03,eu-west,99.99,0
EOF

cat > "${APP_DATA}/ops checklist (prod).txt" <<'EOF'
# Production Nightly Ops Checklist
1. Verify backup archive checksum with sha256sum -c
2. Confirm archive retention count matches policy
3. Ensure zero temp directories leaked in /var/tmp
EOF

cat > "${APP_DATA}/exports/client summary.json" <<'EOF'
{
  "service": "ledger-api",
  "tier": "production",
  "active_tenants": 42,
  "backup_required": true
}
EOF

# Seed 4 older archives (+ valid .sha256 files) so default retention (keep=3) has work to prune.
STAGE_TMP="$(mktemp -d /var/tmp/lt_bashops_seed.XXXXXX)"
trap 'rm -rf -- "${STAGE_TMP}"' EXIT

for day in 01 02 03 04; do
  archive="backup-202501${day}-010000.tar.gz"
  printf 'archived snapshot 2025-01-%s\n' "${day}" > "${STAGE_TMP}/snapshot.txt"
  tar -czf "${BACKUP_DIR}/${archive}" -C "${STAGE_TMP}" snapshot.txt
  (cd "${BACKUP_DIR}" && sha256sum "${archive}" > "${archive}.sha256")
  touch -t "202501${day}0100" "${BACKUP_DIR}/${archive}" "${BACKUP_DIR}/${archive}.sha256"
done

chmod 755 "${BASE_DIR}" "${BIN_DIR}" "${BACKUP_DIR}" "${LOG_DIR}" "${APP_DATA}" "${APP_DATA}/exports"
printf 'Workspace ready at %s\n' "${BASE_DIR}"
