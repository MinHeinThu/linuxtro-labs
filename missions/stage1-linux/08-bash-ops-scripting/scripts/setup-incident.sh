#!/usr/bin/env bash
# setup-incident.sh — Stage 4 Cold Incident setup for 08-bash-ops-scripting.
set -euo pipefail

INC_DIR="/srv/lt_bashops/incident"
LOGS_DIR="${INC_DIR}/logs"
OUT_DIR="${INC_DIR}/out"
SCRIPT_PATH="${INC_DIR}/ops-rollup.sh"

# Clean previous incident state only (mission-scoped).
rm -rf "${INC_DIR}"
find /var/tmp -maxdepth 1 \( -name 'lt_bashops_inc_tmp.*' -o -name 'lt_bashops_inc.lock' -o -name 'lt_bashops_check.*' \) -exec rm -rf -- {} +

mkdir -p "${LOGS_DIR}" "${OUT_DIR}"

# Seed 4 compressed service logs (with spaces in filenames, including a 0-ERROR healthy log).
# Expected counts: auth service=3, billing worker=5, clean health=0, edge proxy=2 -> TOTAL_ERRORS=10.
cat <<'EOF' | gzip -c > "${LOGS_DIR}/auth service.log.gz"
2026-12-26T00:01:02Z INFO auth-svc startup complete
2026-12-26T00:05:11Z INFO token verified user=alice
2026-12-26T00:12:44Z ERROR failed to verify JWT signature kid=k2
2026-12-26T00:19:00Z WARN rate limit approaching ip=10.24.0.18
2026-12-26T00:25:31Z INFO session refreshed user=bob
2026-12-26T01:03:19Z ERROR upstream LDAP bind timeout host=ldap01
2026-12-26T01:15:40Z INFO token verified user=carol
2026-12-26T01:41:09Z INFO mfa challenge passed user=dave
2026-12-26T02:02:55Z WARN certificate expires in 14d
2026-12-26T02:18:10Z ERROR failed to verify JWT signature kid=k9
2026-12-26T02:44:22Z INFO healthcheck ok
2026-12-26T03:00:01Z INFO rotation marker
EOF

cat <<'EOF' | gzip -c > "${LOGS_DIR}/billing worker.log.gz"
2026-12-26T00:02:10Z INFO billing-worker started concurrency=4
2026-12-26T00:08:15Z ERROR invoice #8812 payment gateway 502
2026-12-26T00:14:20Z INFO invoice #8813 settled amount=49.00
2026-12-26T00:22:01Z ERROR invoice #8814 deadlock on ledger_tx
2026-12-26T00:35:49Z ERROR invoice #8815 timeout waiting for db pool
2026-12-26T01:01:00Z WARN retry queue depth=12
2026-12-26T01:19:33Z ERROR invoice #8819 webhook delivery failed
2026-12-26T01:44:50Z INFO invoice #8820 settled amount=199.00
2026-12-26T02:10:05Z ERROR invoice #8821 currency table missing rate
2026-12-26T02:59:59Z INFO worker cycle complete
EOF

cat <<'EOF' | gzip -c > "${LOGS_DIR}/clean health.log.gz"
2026-12-26T00:00:05Z INFO probe /healthz status=200 latency_ms=2
2026-12-26T00:15:05Z INFO probe /healthz status=200 latency_ms=3
2026-12-26T00:30:05Z INFO probe /healthz status=200 latency_ms=2
2026-12-26T00:45:05Z INFO probe /healthz status=200 latency_ms=2
2026-12-26T01:00:05Z INFO probe /healthz status=200 latency_ms=3
2026-12-26T01:15:05Z INFO probe /healthz status=200 latency_ms=2
2026-12-26T01:30:05Z INFO probe /healthz status=200 latency_ms=2
2026-12-26T01:45:05Z INFO probe /healthz status=200 latency_ms=2
EOF

cat <<'EOF' | gzip -c > "${LOGS_DIR}/edge proxy.log.gz"
2026-12-26T00:03:11Z INFO GET /api/v1/status 200 4ms
2026-12-26T00:11:45Z INFO POST /api/v1/orders 201 18ms
2026-12-26T00:29:03Z ERROR upstream connect reset backend=app-02
2026-12-26T00:40:17Z WARN slow upstream response 1820ms
2026-12-26T01:08:22Z INFO GET /api/v1/catalog 200 7ms
2026-12-26T01:33:41Z ERROR TLS handshake failed client=198.51.100.44
2026-12-26T02:01:09Z INFO GET /api/v1/status 200 3ms
2026-12-26T02:28:55Z INFO GET /api/v1/health 200 2ms
2026-12-26T02:55:12Z INFO access log flushed
EOF

# Plant the realistic broken ops maintenance script (multiple real-world Bash anti-patterns).
cat > "${SCRIPT_PATH}" <<'EOF'
#!/usr/bin/env bash
# Nightly error rollup maintenance job

SRC_DIR=$1
OUT_DIR=$2
LOCK_FILE=/var/tmp/lt_bashops_inc.lock

if [ -f $LOCK_FILE ]; then
  echo "Lock file exists, skipping run."
  exit 0
fi

echo $$ > $LOCK_FILE
mkdir -p $OUT_DIR
TMP_DIR=$(mktemp -d /var/tmp/lt_bashops_inc_tmp.XXXXXX)
REPORT_TMP=$TMP_DIR/daily-rollup.txt
> $REPORT_TMP

TOTAL_ERRORS=0
for f in $(ls $SRC_DIR/*.log.gz); do
  base=$(basename $f)
  count=$(gzip -dc $f | grep "ERROR" | wc -l)
  echo "$base: $count" >> $REPORT_TMP
  TOTAL_ERRORS=$((TOTAL_ERRORS + count))
done

echo "TOTAL_ERRORS: $TOTL_ERRORS" >> $REPORT_TMP
sha256sum $REPORT_TMP > $OUT_DIR/daily-rollup.txt.sha256
mv $REPORT_TMP $OUT_DIR/daily-rollup.txt

rm -rf $TMP_DIR
rm -f $LOCK_FILE
echo "Rollup complete."
EOF

# Security defect: world-writable ops script (0777).
chmod 0777 "${SCRIPT_PATH}"

# Plant realistic observable outage state (stale lock, leaked temp dirs, broken report & checksum).
printf '999999\n' > /var/tmp/lt_bashops_inc.lock
mkdir -p /var/tmp/lt_bashops_inc_tmp.leaked1 /var/tmp/lt_bashops_inc_tmp.leaked2
printf 'stale temp artifact\n' > /var/tmp/lt_bashops_inc_tmp.leaked1/daily-rollup.txt

cat > "${OUT_DIR}/daily-rollup.txt" <<'EOF'
auth: 0
service.log.gz: 0
TOTAL_ERRORS: 
EOF

printf 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  /var/tmp/lt_bashops_inc_tmp.leaked1/daily-rollup.txt\n' \
  > "${OUT_DIR}/daily-rollup.txt.sha256"

chmod 755 "${INC_DIR}" "${LOGS_DIR}" "${OUT_DIR}"
printf 'Incident environment ready at %s\n' "${INC_DIR}"
