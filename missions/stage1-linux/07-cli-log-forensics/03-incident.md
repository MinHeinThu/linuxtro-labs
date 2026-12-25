# Incident Ticket: INC-0742 — Edge Checkout 5xx Spike & Config Drift

- **Severity:** SEV-2 (Production Degraded)
- **Host:** `edge-gw-01` (this VM)
- **Scope:** `/srv/lt_forensics_inc/`

---

## Observable Symptoms

1. Monitoring fired a high-error alert on the `edge-checkout` gateway: HTTP `5xx` responses spiked across the edge access log shards, and batch payment workers began logging non-retryable critical failures in JSON-lines logs.
2. A junior on-call engineer ran `/srv/lt_forensics_inc/bin/health-dump.sh | grep ...` to collect failing checks, saw error messages scroll past on their screen, yet ended up with an empty output file.
3. A security posture alert flagged unapproved production configuration drift (debug flags, weak TLS minimums, deprecated backend IP references, and stale leftover files) somewhere under `/srv/lt_forensics_inc/etc/`, along with unauthorized world-writable files under `/srv/lt_forensics_inc/var/`.

---

## Rules of Engagement

- Treat every file under `/srv/lt_forensics_inc/logs/` as **immutable forensic evidence**. Do not edit, truncate, or remove any log file.
- Do not break healthy control services or drop valid service identifiers (`service_id`, `signing_key_id`) while repairing configs.
- Write all required incident reports under `/srv/lt_forensics_inc/reports/`.

---

## Acceptance Criteria (Close Ticket)

1. **Aggregated 5xx Summary (`/srv/lt_forensics_inc/reports/incident-summary.txt`):**
   - Analyze **all** `.log` shards under `/srv/lt_forensics_inc/logs/` together.
   - Determine the single client IP with the highest total `5xx` (`500`–`599`) count, its exact total `5xx` count, and the HTTP request path with the highest total `5xx` count.
   - Write exactly three `key=value` lines:
     ```
     top_5xx_ip=<ip>
     top_5xx_count=<count>
     top_5xx_path=<path>
     ```

2. **Non-Retryable Critical Transactions (`/srv/lt_forensics_inc/reports/failed-tx.txt`):**
   - Across **all** `.jsonl` files under `/srv/lt_forensics_inc/logs/`, extract every unique `tx_id` where `severity` is `"CRITICAL"` and `retryable` is `false`.
   - Save sorted ascending, raw strings (no quotes), one per line.

3. **Health Dump Error Capture (`/srv/lt_forensics_inc/reports/health-errors.txt`):**
   - Run `/srv/lt_forensics_inc/bin/health-dump.sh` capturing all output streams, and save only the `ERROR` and `FATAL` lines.

4. **Config Drift & Hygiene Remediation (`/srv/lt_forensics_inc/etc/`):**
   - Across all `.conf` files in `/srv/lt_forensics_inc/etc/` (including subdirectories):
     - Ensure `debug_mode=false` everywhere.
     - Ensure `tls_min_version=1.3` everywhere.
     - Replace every reference to deprecated backend `169.254.99.99` with `10.90.10.50` without altering unrelated healthy backends.
     - Remove world-writable permissions from any `.conf` file and remove any stale backup/temp files (`*.bak`, `*.orig`, `*.tmp`) under `/srv/lt_forensics_inc/etc/`.

5. **Rogue File Evidence & Lockdown (`/srv/lt_forensics_inc/var/`):**
   - **Before changing permissions**, find all world-writable regular files under `/srv/lt_forensics_inc/var/` (including hidden files) and write their sorted absolute paths to `/srv/lt_forensics_inc/reports/rogue-files.txt`.
   - Then remove world-write permission (`o-w`) from every flagged file under `/srv/lt_forensics_inc/var/`.

---

## Verify

```bash
sudo lt-lab check 07-cli-log-forensics
```
