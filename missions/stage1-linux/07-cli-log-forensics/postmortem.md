# Postmortem: CLI Log & File Forensics (INC-0742)

## What Actually Happened

1. **Sharded Log Blind Spot:**
   Looking at `edge-01.log` alone made `198.51.100.88` (14 errors) appear to be the top `5xx` source. Aggregating across all three shards (`edge-01.log`, `edge-02.log`, `edge-03.log`) revealed that `203.0.113.190` actually triggered **36** `5xx` errors against `/api/v2/capture` (41 total `5xx` across all clients on that path). Meanwhile, `192.0.2.55` produced 35 `403` responses (client auth denials, not server faults) and normal `200` lines contained `503ms`/`req_5029` — proving why column-aware `awk` (`$5 >= 500 && $5 < 600`) beats blind `grep`.

2. **Structured JSON-Lines Filtering:**
   Payment worker logs were split across `worker-a.jsonl` and `worker-b.jsonl`, with duplicate `tx_id` entries (`tx-70044`) and mixed `retryable` flags. Using `jq -r 'select(.severity == "CRITICAL" and .retryable == false) | .tx_id' ... | sort -u` extracted the exact four permanently failed transactions (`tx-70019`, `tx-70044`, `tx-70102`, `tx-70118`) without regex fragility.

3. **Missing `stderr` Stream (`2>&1`):**
   `/srv/lt_forensics_inc/bin/health-dump.sh` followed Unix convention by printing healthy status to `stdout` (FD 1) and `ERROR`/`FATAL` diagnostics to `stderr` (FD 2). Piping directly into `grep` only searched FD 1, producing an empty report while errors printed straight to the terminal. Merging streams with `2>&1` before the pipe captured all three errors cleanly.

4. **Nested Config Drift & Hidden World-Writable Files:**
   Drifted configs (`debug_mode=true`, `tls_min_version=1.1`/`1.2`, stale `169.254.99.99`, and a world-writable `capture-api.conf` plus leftover `.bak` file) lived across nested directories under `/srv/lt_forensics_inc/etc/`. Likewise, `/srv/lt_forensics_inc/var/cache/.override-token.tmp` was a hidden dotfile with `0666` permissions that a plain `ls` misses, whereas `find -type f -perm -0002` caught both it and `replay.sh` reliably while ignoring symlinks.

---

## Under the Hood

- **Why `sort` before `uniq -c`?** `uniq` only compares consecutive lines in $O(1)$ memory; unsorted duplicates stay split across multiple counts.
- **Why `-type f` with `find -perm -0002`?** On Linux, symlinks always have mode `0777` (`lrwxrwxrwx`), so omitting `-type f` causes false positives on harmless symlinks.
- **Why collect evidence before `chmod` or `sed -i`?** Once you run `chmod o-w`, the audit trail of which files were compromised disappears. Real incident response always snapshots paths/hashes first, never edits raw logs, and previews `sed` output before `-i`.

---

## Production Prevention

1. **Immutable centralized logging:** Ship logs off-host to append-only storage (journald + rsyslog/Vector/Loki) so local nodes never serve as the sole forensic record.
2. **Configuration as Code (Ansible/GitOps):** Enforce `debug_mode=false`, `tls_min_version=1.3`, and file mode `0640`/`0644` from version-controlled templates, and run drift audits automatically.
3. **CI/Deploy hygiene checks:** Reject deployments that leave `*.bak`/`*.tmp` files in `conf.d/` or any world-writable files (`find ... -type f -perm -0002`) in runtime trees.
4. **Structured stderr handling in cron/monitors:** Capture both streams (`2>&1`) in scheduled health collectors and alert on non-zero exit codes rather than parsing stdout alone.
