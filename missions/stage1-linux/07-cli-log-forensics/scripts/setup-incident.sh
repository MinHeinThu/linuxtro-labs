#!/usr/bin/env bash
set -euo pipefail

BASE="/srv/lt_forensics_inc"
META="/var/tmp/lt_forensics_meta"

if ! command -v jq >/dev/null 2>&1; then
  printf 'ERROR: jq is required for this mission. Install jq first.\n' >&2
  exit 1
fi

rm -rf "${BASE}" "${META}/incident-logs.sha256"
mkdir -p \
  "${BASE}/logs" \
  "${BASE}/bin" \
  "${BASE}/etc/edge" \
  "${BASE}/etc/workers" \
  "${BASE}/var/cache" \
  "${BASE}/var/spool/jobs" \
  "${BASE}/reports" \
  "${META}"

chmod 0700 "${META}"

# 1. Generate 3 sharded access log files
# Aggregated 5xx totals across edge-01.log + edge-02.log + edge-03.log:
#   IPs:
#     203.0.113.190 -> 11 + 13 + 12 = 36  (#1 overall, though #2 in edge-01.log!)
#     198.51.100.88 -> 14 +  6 +  4 = 24  (#1 in edge-01.log alone — shard trap!)
#     192.0.2.77    ->  0 +  0 +  5 =  5
#   Paths (5xx only):
#     /api/v2/capture -> 11 + 13 + 12 + 5 = 41  (#1)
#     /api/v2/refund  -> 14 +  6          = 20
#     /api/v2/health  ->  4               =  4
#   Decoys:
#     192.0.2.55 -> 35x403 (4xx, NOT 5xx)
#     benign 200 lines with 503ms latency and req_5029 IDs

emit_shard() {
  local file="$1" ts="$2" ip="$3" method="$4" path="$5" status="$6" lat="$7" req="$8"
  printf '%s %s %s %s %s %s %s\n' "${ts}" "${ip}" "${method}" "${path}" "${status}" "${lat}" "${req}" >> "${file}"
}

S1="${BASE}/logs/edge-01.log"
S2="${BASE}/logs/edge-02.log"
S3="${BASE}/logs/edge-03.log"
: > "${S1}"
: > "${S2}"
: > "${S3}"

for ((i = 1; i <= 35; i++)); do
  ts="$(printf '2026-04-12T03:10:%02dZ' "$((i % 60))")"
  emit_shard "${S1}" "${ts}" "192.0.2.55" "GET" "/api/v2/admin" "403" "3ms" "req_deny_${i}"
  if (( i <= 14 )); then
    emit_shard "${S1}" "${ts}" "198.51.100.88" "POST" "/api/v2/refund" "502" "$((910 + i * 9))ms" "req_s1_r_${i}"
  fi
  if (( i <= 11 )); then
    emit_shard "${S1}" "${ts}" "203.0.113.190" "POST" "/api/v2/capture" "503" "$((1300 + i * 12))ms" "req_s1_c_${i}"
  fi
  if (( i <= 8 )); then
    emit_shard "${S1}" "${ts}" "10.90.1.12" "GET" "/api/v2/status" "200" "$((20 + i))ms" "req_s1_ok_${i}"
  fi
done
# Tricky 200 decoys in shard 1
emit_shard "${S1}" "2026-04-12T03:10:58Z" "10.90.1.12" "POST" "/api/v2/capture" "200" "503ms" "req_5029"
emit_shard "${S1}" "2026-04-12T03:10:59Z" "10.90.1.12" "POST" "/api/v2/refund" "200" "500ms" "req_5008"

for ((i = 1; i <= 13; i++)); do
  ts="$(printf '2026-04-12T03:11:%02dZ' "$((i * 3 % 60))")"
  emit_shard "${S2}" "${ts}" "203.0.113.190" "POST" "/api/v2/capture" "504" "$((2100 + i * 15))ms" "req_s2_c_${i}"
  if (( i <= 6 )); then
    emit_shard "${S2}" "${ts}" "198.51.100.88" "POST" "/api/v2/refund" "500" "$((740 + i * 10))ms" "req_s2_r_${i}"
  fi
  if (( i <= 10 )); then
    emit_shard "${S2}" "${ts}" "10.90.1.15" "POST" "/api/v2/capture" "200" "$((35 + i))ms" "req_s2_ok_${i}"
  fi
done

for ((i = 1; i <= 12; i++)); do
  ts="$(printf '2026-04-12T03:12:%02dZ' "$((i * 4 % 60))")"
  emit_shard "${S3}" "${ts}" "203.0.113.190" "POST" "/api/v2/capture" "502" "$((1640 + i * 11))ms" "req_s3_c_${i}"
  if (( i <= 5 )); then
    emit_shard "${S3}" "${ts}" "192.0.2.77" "POST" "/api/v2/capture" "500" "$((990 + i * 8))ms" "req_s3_b_${i}"
  fi
  if (( i <= 4 )); then
    emit_shard "${S3}" "${ts}" "198.51.100.88" "GET" "/api/v2/health" "502" "512ms" "req_s3_h_${i}"
  fi
done

chmod 0644 "${S1}" "${S2}" "${S3}"

# 2. Generate 2 JSON-Lines worker logs (with cross-file duplicate tx-70044)
cat > "${BASE}/logs/worker-a.jsonl" <<'EOF'
{"ts":"2026-04-12T03:10:12Z","worker":"worker-a","severity":"INFO","retryable":false,"tx_id":"tx-70001","reason":"settled"}
{"ts":"2026-04-12T03:10:24Z","worker":"worker-a","severity":"CRITICAL","retryable":false,"tx_id":"tx-70044","reason":"ledger_reject"}
{"ts":"2026-04-12T03:10:41Z","worker":"worker-a","severity":"CRITICAL","retryable":true,"tx_id":"tx-70088","reason":"temp_lock_wait"}
{"ts":"2026-04-12T03:11:02Z","worker":"worker-a","severity":"ERROR","retryable":false,"tx_id":"tx-70091","reason":"card_expired"}
{"ts":"2026-04-12T03:11:19Z","worker":"worker-a","severity":"CRITICAL","retryable":false,"tx_id":"tx-70019","reason":"settlement_corrupt"}
EOF

cat > "${BASE}/logs/worker-b.jsonl" <<'EOF'
{"ts":"2026-04-12T03:11:25Z","worker":"worker-b","severity":"CRITICAL","retryable":false,"tx_id":"tx-70118","reason":"upstream_abort"}
{"ts":"2026-04-12T03:11:40Z","worker":"worker-b","severity":"WARN","retryable":false,"tx_id":"tx-70125","reason":"slow_ack"}
{"ts":"2026-04-12T03:12:03Z","worker":"worker-b","severity":"CRITICAL","retryable":false,"tx_id":"tx-70044","reason":"duplicate_abort"}
{"ts":"2026-04-12T03:12:18Z","worker":"worker-b","severity":"CRITICAL","retryable":true,"tx_id":"tx-70130","reason":"pool_busy"}
{"ts":"2026-04-12T03:12:44Z","worker":"worker-b","severity":"CRITICAL","retryable":false,"tx_id":"tx-70102","reason":"tls_downgrade_drop"}
EOF

chmod 0644 "${BASE}/logs/worker-a.jsonl" "${BASE}/logs/worker-b.jsonl"

# Record immutable forensic hashes for all 5 incident logs
sha256sum \
  "${S1}" "${S2}" "${S3}" \
  "${BASE}/logs/worker-a.jsonl" \
  "${BASE}/logs/worker-b.jsonl" \
  > "${META}/incident-logs.sha256"
chmod 0600 "${META}/incident-logs.sha256"

# 3. Create health-dump.sh (INFO -> stdout, ERROR/FATAL -> stderr)
cat > "${BASE}/bin/health-dump.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

printf '2026-04-12T03:11:01Z INFO  svc=metrics-agent msg="telemetry pipeline ok"\n'
printf '2026-04-12T03:11:04Z ERROR pool=capture-db msg="stale endpoint 169.254.99.99 unreachable"\n' >&2
printf '2026-04-12T03:11:05Z INFO  svc=refund-api msg="worker queue depth normal"\n'
printf '2026-04-12T03:11:05Z FATAL svc=capture-api msg="TLS version downgrade detected"\n' >&2
printf '2026-04-12T03:11:06Z ERROR svc=settle-worker msg="debug_mode enabled in production profile"\n' >&2
printf '2026-04-12T03:11:07Z INFO  node=edge-gw-01 msg="disk and memory within thresholds"\n'
EOF
chmod 0755 "${BASE}/bin/health-dump.sh"

# 4. Create nested drifted configs + healthy control config + stale .bak
cat > "${BASE}/etc/edge/capture-api.conf" <<'EOF'
service_id=capture-api
signing_key_id=key-cap-09
backend_ip=169.254.99.99
tls_min_version=1.1
debug_mode=true
EOF

cat > "${BASE}/etc/edge/refund-api.conf" <<'EOF'
service_id=refund-api
signing_key_id=key-ref-04
backend_ip=10.90.10.50
tls_min_version=1.2
debug_mode=false
EOF

cat > "${BASE}/etc/edge/metrics-agent.conf" <<'EOF'
service_id=metrics-agent
signing_key_id=key-met-02
backend_ip=10.90.10.80
tls_min_version=1.3
debug_mode=false
EOF

cat > "${BASE}/etc/workers/settle-worker.conf" <<'EOF'
service_id=settle-worker
signing_key_id=key-set-11
backend_ip=169.254.99.99
tls_min_version=1.3
debug_mode=true
EOF

chmod 0666 "${BASE}/etc/edge/capture-api.conf"
chmod 0644 \
  "${BASE}/etc/edge/refund-api.conf" \
  "${BASE}/etc/edge/metrics-agent.conf" \
  "${BASE}/etc/workers/settle-worker.conf"

# Leftover deploy backup artifact
cp "${BASE}/etc/edge/capture-api.conf" "${BASE}/etc/edge/capture-api.conf.bak"
chmod 0644 "${BASE}/etc/edge/capture-api.conf.bak"

# 5. Create runtime /var tree with hidden dotfile + world-writable script + symlink decoy
printf 'cache_epoch=1744427400\n' > "${BASE}/var/cache/index.dat"
printf 'OVERRIDE_TOKEN=temp-debug\n' > "${BASE}/var/cache/.override-token.tmp"
printf 'queue_state=idle\n' > "${BASE}/var/spool/jobs/state.txt"
printf '#!/usr/bin/env bash\necho "replay job"\n' > "${BASE}/var/spool/jobs/replay.sh"

chmod 0644 "${BASE}/var/cache/index.dat" "${BASE}/var/spool/jobs/state.txt"
chmod 0666 "${BASE}/var/cache/.override-token.tmp"
chmod 0777 "${BASE}/var/spool/jobs/replay.sh"

ln -s "${BASE}/var/spool/jobs/state.txt" "${BASE}/var/spool/jobs/latest-state.txt"

printf 'Incident workspace provisioned under %s\n' "${BASE}"
