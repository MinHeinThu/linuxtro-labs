#!/usr/bin/env bash
set -euo pipefail

BASE="/srv/lt_forensics"

if [[ ! -d "${BASE}/conf.d" || ! -d "${BASE}/reports" ]]; then
  printf 'ERROR: %s not initialized. Run build setup first.\n' "${BASE}" >&2
  exit 1
fi

# Silent realistic regressions (no spoilers printed):
# 1. Config drift in ledger-worker and checkout-api + stray backup artifact
sed -i 's/^upstream_host=.*/upstream_host=legacy-db-01.internal/' "${BASE}/conf.d/ledger-worker.conf"
sed -i 's/^tls_verify=.*/tls_verify=false/' "${BASE}/conf.d/checkout-api.conf"
cp "${BASE}/conf.d/checkout-api.conf" "${BASE}/conf.d/checkout-api.conf.bak"

# 2. Simulate broken cron capture that omitted 2>&1 on probe-upstreams.sh
"${BASE}/bin/probe-upstreams.sh" 2>/dev/null > "${BASE}/reports/probe-errors.txt" || true

# 3. Re-introduce unsafe world-writable mode on an existing staging hook
chmod 0777 "${BASE}/staging/releases/v2.4/hook.sh"
