#!/usr/bin/env bash
set -euo pipefail

BASE="/srv/lt_forensics"
META="/var/tmp/lt_forensics_meta"

if ! command -v jq >/dev/null 2>&1; then
  printf 'ERROR: jq is required for this mission. Install jq first.\n' >&2
  exit 1
fi

rm -rf "${BASE}" "${META}/build-logs.sha256"
mkdir -p \
  "${BASE}/logs" \
  "${BASE}/conf.d" \
  "${BASE}/bin" \
  "${BASE}/reports" \
  "${BASE}/staging/releases/v2.3" \
  "${BASE}/staging/releases/v2.4" \
  "${BASE}/staging/cache/edge" \
  "${BASE}/staging/templates" \
  "${META}"

chmod 0700 "${META}"

# 1. Generate realistic HTTP gateway access log (deterministic counts, interleaved).
# Columns: $1=timestamp $2=client_ip $3=method $4=path $5=status $6=latency $7=req_id
# 5xx totals:
#   203.0.113.44  -> 29 (10x502, 10x503, 9x504)
#   198.51.100.23 -> 17 (9x500, 8x502)
#   192.0.2.91    ->  9 (5x503, 4x504)
#   10.42.8.19    ->  3 (3x500)
# Decoys:
#   198.51.100.77 -> 42x429 (4xx rate-limited, NOT 5xx)
#   200 responses with 500ms/502ms/503ms latency and req_5020/req_5001 IDs
ACCESS_LOG="${BASE}/logs/gateway-access.log"
: > "${ACCESS_LOG}"

seq_ts() {
  local idx="$1"
  local min=$((idx / 60))
  local sec=$((idx % 60))
  printf '2026-04-12T08:%02d:%02dZ' "${min}" "${sec}"
}

tick=1
emit_log() {
  local ip="$1" method="$2" path="$3" status="$4" lat="$5" req="$6"
  printf '%s %s %s %s %s %s %s\n' "$(seq_ts "${tick}")" "${ip}" "${method}" "${path}" "${status}" "${lat}" "${req}" >> "${ACCESS_LOG}"
  tick=$((tick + 1))
}

# Round-robin interleaving so timestamps look realistic and IPs are not pre-grouped
for ((i = 1; i <= 42; i++)); do
  emit_log "198.51.100.77" "POST" "/api/v1/auth/login" "429" "$((4 + (i % 7)))ms" "req_429_${i}"

  if (( i <= 29 )); then
    if (( i <= 10 )); then
      st="502"
    elif (( i <= 20 )); then
      st="503"
    else
      st="504"
    fi
    emit_log "203.0.113.44" "POST" "/api/v1/checkout" "${st}" "$((1200 + i * 17))ms" "req_chk_${i}"
  fi

  if (( i <= 17 )); then
    if (( i <= 9 )); then st="500"; else st="502"; fi
    emit_log "198.51.100.23" "POST" "/api/v1/payments" "${st}" "$((880 + i * 11))ms" "req_pay_${i}"
  fi

  if (( i <= 9 )); then
    if (( i <= 5 )); then st="503"; else st="504"; fi
    emit_log "192.0.2.91" "POST" "/api/v1/checkout" "${st}" "$((1450 + i * 13))ms" "req_edge_${i}"
  fi

  if (( i <= 3 )); then
    emit_log "10.42.8.19" "GET" "/api/v1/health" "500" "620ms" "req_hlth_${i}"
  fi

  if (( i <= 20 )); then
    emit_log "10.42.8.20" "GET" "/api/v1/catalog" "200" "$((18 + i))ms" "req_cat_${i}"
  fi

  if (( i <= 10 )); then
    emit_log "10.42.9.11" "GET" "/api/v1/orders/${i}" "404" "14ms" "req_nf_${i}"
  fi
done

# Tricky benign 200 lines containing "500"/"502"/"503" in latency or request ID
emit_log "10.42.8.19" "POST" "/api/v1/checkout" "200" "502ms" "req_5020"
emit_log "10.42.8.19" "POST" "/api/v1/checkout" "200" "503ms" "req_5031"
emit_log "10.42.8.20" "GET" "/api/v1/catalog" "200" "500ms" "req_5001"
emit_log "10.42.9.11" "POST" "/api/v1/payments" "201" "504ms" "req_5049"

chmod 0644 "${ACCESS_LOG}"

# 2. Generate structured JSON-Lines application log
cat > "${BASE}/logs/app-events.jsonl" <<'EOF'
{"ts":"2026-04-12T08:01:10Z","service":"billing-api","level":"INFO","code":"OK","trace_id":"tr-9003","latency_ms":5100}
{"ts":"2026-04-12T08:01:18Z","service":"billing-api","level":"ERROR","code":"E_UPSTREAM_TIMEOUT","trace_id":"tr-4405","latency_ms":6210}
{"ts":"2026-04-12T08:02:01Z","service":"auth-edge","level":"ERROR","code":"E_TOKEN_SIG","trace_id":"tr-9005","latency_ms":4100}
{"ts":"2026-04-12T08:02:14Z","service":"billing-api","level":"WARN","code":"W_RETRY_SLOW","trace_id":"tr-9002","latency_ms":4500}
{"ts":"2026-04-12T08:02:45Z","service":"billing-api","level":"ERROR","code":"E_DB_DEADLOCK","trace_id":"tr-1042","latency_ms":3150}
{"ts":"2026-04-12T08:03:02Z","service":"ledger-worker","level":"FATAL","code":"E_DISK_FLUSH","trace_id":"tr-9004","latency_ms":7200}
{"ts":"2026-04-12T08:03:19Z","service":"billing-api","level":"ERROR","code":"E_POOL_EXHAUSTED","trace_id":"tr-9001","latency_ms":2999}
{"ts":"2026-04-12T08:03:44Z","service":"billing-api","level":"FATAL","code":"E_TLS_RESET","trace_id":"tr-2088","latency_ms":4920}
{"ts":"2026-04-12T08:04:05Z","service":"notify-svc","level":"ERROR","code":"E_SMTP_DROP","trace_id":"tr-9010","latency_ms":3800}
{"ts":"2026-04-12T08:04:18Z","service":"billing-api","level":"ERROR","code":"E_DB_DEADLOCK","trace_id":"tr-1042","latency_ms":3420}
{"ts":"2026-04-12T08:04:50Z","service":"billing-api","level":"INFO","code":"OK","trace_id":"tr-9011","latency_ms":48}
{"ts":"2026-04-12T08:05:11Z","service":"billing-api","level":"ERROR","code":"E_GATEWAY_504","trace_id":"tr-3190","latency_ms":3000}
{"ts":"2026-04-12T08:05:39Z","service":"billing-api","level":"ERROR","code":"E_CARD_DECLINED","trace_id":"tr-9012","latency_ms":180}
{"ts":"2026-04-12T08:06:02Z","service":"billing-api","level":"ERROR","code":"E_LEDGER_TIMEOUT","trace_id":"tr-5512","latency_ms":3890}
{"ts":"2026-04-12T08:06:30Z","service":"ledger-worker","level":"ERROR","code":"E_QUEUE_STALL","trace_id":"tr-9013","latency_ms":5200}
{"ts":"2026-04-12T08:07:01Z","service":"billing-api","level":"WARN","code":"W_CACHE_MISS","trace_id":"tr-9014","latency_ms":3250}
EOF
chmod 0644 "${BASE}/logs/app-events.jsonl"

# Record immutable forensic hashes for raw logs
sha256sum "${ACCESS_LOG}" "${BASE}/logs/app-events.jsonl" > "${META}/build-logs.sha256"
chmod 0600 "${META}/build-logs.sha256"

# 3. Create upstream probe script that sends [OK] to stdout and [ERR] to stderr
cat > "${BASE}/bin/probe-upstreams.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

printf '[OK]  node=pay-backend-01 status=healthy latency_ms=11\n'
printf '[ERR] node=pay-backend-02 code=E_TLS_EXPIRED latency_ms=112\n' >&2
printf '[OK]  node=pay-backend-03 status=healthy latency_ms=14\n'
printf '[ERR] node=pay-backend-04 code=E_CONN_REFUSED latency_ms=4\n' >&2
printf '[OK]  node=ledger-sync-02 status=healthy latency_ms=22\n'
printf '[ERR] node=ledger-sync-01 code=E_TIMEOUT latency_ms=5002\n' >&2
printf '[OK]  node=notify-relay-01 status=healthy latency_ms=19\n'
EOF
chmod 0755 "${BASE}/bin/probe-upstreams.sh"

# 4. Create service configs under conf.d/
cat > "${BASE}/conf.d/billing-api.conf" <<'EOF'
# Checkout Gateway — billing-api service profile
service_name=billing-api
upstream_host=legacy-db-01.internal
upstream_port=5432
tls_verify=false
max_retries=3
auth_token_ref=vault://prod/billing/v4
EOF

cat > "${BASE}/conf.d/checkout-api.conf" <<'EOF'
# Checkout Gateway — checkout-api service profile
service_name=checkout-api
upstream_host=legacy-db-01.internal
upstream_port=5432
tls_verify=false
max_retries=2
auth_token_ref=vault://prod/checkout/v7
EOF

cat > "${BASE}/conf.d/ledger-worker.conf" <<'EOF'
# Checkout Gateway — ledger-worker service profile
service_name=ledger-worker
upstream_host=legacy-db-01.internal
upstream_port=5432
tls_verify=true
max_retries=5
auth_token_ref=vault://prod/ledger/v2
EOF

cat > "${BASE}/conf.d/notify-svc.conf" <<'EOF'
# Checkout Gateway — notify-svc mail relay profile (DO NOT redirect to DB)
service_name=notify-svc
upstream_host=mail-relay-01.internal
upstream_port=587
tls_verify=true
max_retries=2
auth_token_ref=vault://prod/notify/v3
EOF

chmod 0644 "${BASE}/conf.d/"*.conf

# 5. Populate staging tree with normal files, 1 symlink, and 3 world-writable regular files
printf 'release=2.3.1\n' > "${BASE}/staging/releases/v2.3/manifest.txt"
printf 'checksum=ab12cd34\n' > "${BASE}/staging/releases/v2.3/checksums.txt"
printf 'release=2.4.0\n' > "${BASE}/staging/releases/v2.4/manifest.txt"
printf '#!/usr/bin/env bash\necho "post-deploy hook"\n' > "${BASE}/staging/releases/v2.4/hook.sh"
printf 'session_cache_v2\n' > "${BASE}/staging/cache/edge/session-dump.dat"
printf 'warm_keys=42\n' > "${BASE}/staging/cache/edge/metrics.txt"
printf 'PORT=8443\n' > "${BASE}/staging/templates/base.env"
printf 'DEBUG_OVERRIDE=1\n' > "${BASE}/staging/templates/override.env"

chmod 0644 \
  "${BASE}/staging/releases/v2.3/manifest.txt" \
  "${BASE}/staging/releases/v2.3/checksums.txt" \
  "${BASE}/staging/releases/v2.4/manifest.txt" \
  "${BASE}/staging/cache/edge/metrics.txt" \
  "${BASE}/staging/templates/base.env"

# Symlink decoy (mode shows lrwxrwxrwx, must NOT be counted as -type f)
ln -s "${BASE}/staging/releases/v2.4/manifest.txt" "${BASE}/staging/releases/current-manifest.txt"

# Exactly 3 world-writable regular files
chmod 0666 "${BASE}/staging/cache/edge/session-dump.dat"
chmod 0777 "${BASE}/staging/releases/v2.4/hook.sh"
chmod 0666 "${BASE}/staging/templates/override.env"

printf 'Build workspace ready under %s\n' "${BASE}"
