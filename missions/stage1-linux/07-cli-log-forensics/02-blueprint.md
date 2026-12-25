# Build Blueprint: Gateway Log Forensics & Safe Config Remediation

## Scenario

You are the on-call systems engineer inspecting the checkout gateway workspace under `/srv/lt_forensics/`. A recent release left behind noisy error logs, failing upstream probes, drifted service configs, and insecure file permissions under staging.

**Forensic Integrity Rule:** Do **not** edit, truncate, or delete any raw log files inside `/srv/lt_forensics/logs/`. All reports must be written into `/srv/lt_forensics/reports/`.

---

## Build Requirements

Complete all 5 deliverables below:

### 1. Top 3 HTTP `5xx` Client IPs
- Source: `/srv/lt_forensics/logs/gateway-access.log`
- Inspect the log format first (`head -n 5`).
- Count all requests whose **HTTP status code column** is in the `5xx` range (`500`–`599`). Do not count `4xx` responses or lines where `50x` merely appears in a latency value or request ID.
- Write the **top 3** client IPs, ordered highest count to lowest count, to:
  `/srv/lt_forensics/reports/top-5xx-ips.txt`
- Format per line: `<count> <ip>` (for example: `12 192.0.2.10`; standard `uniq -c` leading spaces are fine).

### 2. Slow Billing Error Trace IDs (`jq`)
- Source: `/srv/lt_forensics/logs/app-events.jsonl`
- Extract all `trace_id` values matching **all** of these conditions:
  - `service` is `"billing-api"`
  - `level` is `"ERROR"` or `"FATAL"`
  - `latency_ms` is `3000` or greater (`>= 3000`)
- Write the **deduplicated**, **ascending-sorted**, raw trace IDs (no JSON quotes, one per line) to:
  `/srv/lt_forensics/reports/slow-billing-traces.txt`

### 3. Upstream Probe Error Capture (`2>&1`)
- Source command: `/srv/lt_forensics/bin/probe-upstreams.sh`
- Run the probe script, capture **both** `stdout` and `stderr`, filter only the `[ERR]` lines, and write them to:
  `/srv/lt_forensics/reports/probe-errors.txt`

### 4. Safe In-Place Config Remediation (`sed`)
- Scope: `/srv/lt_forensics/conf.d/*.conf`
- Update every config referencing `upstream_host=legacy-db-01.internal` so it points to `upstream_host=prod-db-02.internal`.
- Update every `tls_verify=false` setting to `tls_verify=true`.
- Preserve all other settings (`upstream_port`, `auth_token_ref`, comments, and unrelated hosts such as `notify-svc.conf`).
- Leave **zero** stray backup/temp files (`*.bak`, `*.tmp`, `*~`) inside `/srv/lt_forensics/conf.d/`, and ensure no config file is world-writable.

### 5. Forensic File Audit & Permission Hardening (`find`)
- Scope: `/srv/lt_forensics/staging/`
- **Step A (Evidence first):** Find every **regular file** under `/srv/lt_forensics/staging/` that currently has world-writable permissions (`o+w`), sort their absolute paths ascending, and save the list to:
  `/srv/lt_forensics/reports/world-writable.txt`
- **Step B (Remediate second):** Remove world-write permission (`o-w`) from all of those files so zero world-writable regular files remain under `/srv/lt_forensics/staging/`.

---

## Tool Palette (No Copy-Paste Chains)

- Inspect before editing: `head`, `cat`, `ls -la`, `grep -rn`
- Column filtering & counting: `awk`, `sort`, `uniq -c`, `sort -rn`, `head -n 3`
- JSON-Lines querying: `jq -r 'select(...) | .field'`
- Stream redirection: `cmd 2>&1 | grep ...`
- Safe stream editing: `sed 's/old/new/g' file` (preview first), then `sed -i`
- Tree search & hardening: `find <dir> -type f -perm -0002`, `chmod o-w`

---

## Verify

When finished, run:
```bash
sudo lt-lab check 07-cli-log-forensics
```
