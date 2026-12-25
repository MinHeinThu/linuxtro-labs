# Post-Mortem — `08-bash-ops-scripting`

## Root Cause Summary (Stage 4 Incident)

Seven compounding shell scripting anti-patterns turned `/srv/lt_bashops/incident/ops-rollup.sh` into a silent production failure:

1. **Missing Strict Mode (`set -euo pipefail`)** — Errors in commands, unset variables, and upstream pipeline failures were silently ignored, allowing the script to exit `0` ("green" in monitoring) even when data was corrupted or missing.
2. **Silent Variable Typo (`$TOTL_ERRORS`)** — Without `set -u` (`nounset`), referencing `$TOTL_ERRORS` instead of `$TOTAL_ERRORS` expanded to an empty string instead of aborting.
3. **Word Splitting via `for f in $(ls $SRC_DIR/*.log.gz)`** — Unquoted command substitution split filenames containing spaces (`auth service.log.gz`) into invalid tokens (`auth`, `service.log.gz`). Using `shopt -s nullglob` with a quoted array `files=( "$SRC_DIR"/*.log.gz )` preserves exact filenames regardless of whitespace.
4. **Pipeline Masking & The `grep` Exit-1 Trap** — In `gzip -dc $f | grep "ERROR" | wc -l`:
   - Without `pipefail`, a corrupted `.log.gz` failed in `gzip`, but `wc -l` printed `0` and exited `0` (silent corruption).
   - Simply turning on `pipefail` without replacing `grep` would break on healthy logs (`clean health.log.gz`) because `grep` exits `1` when zero lines match.
   - Replacing `grep | wc -l` with `awk '/ERROR/ {c++} END {print c+0}'` solves both: healthy 0-error files exit `0` with `0`, while corrupted archives fail in `gzip -dc` and abort the pipeline loudly.
5. **No `EXIT` Trap + False-Green Lock Check** — The script exited `0` when a stale lockfile existed (hiding skipped runs) and only deleted the lock and temp directory at the bottom of the file, leaking both on any early error.
6. **Absolute Staging Path in `.sha256`** — Running `sha256sum "$TMP_DIR/daily-rollup.txt"` recorded the deleted `/var/tmp/...` path inside the checksum file, breaking `sha256sum -c`. Computing checksums with a relative filename inside the staging directory makes verification portable.
7. **World-Writable Permissions (`0777`)** — Any unprivileged local user could modify a root-executed maintenance script and escalate privileges on the next scheduled run.

## Production Prevention Checklist

- **Enforce `shellcheck` in CI** on every `.sh` file before merge (catches unquoted variables, `for f in $(ls ...)`, and dead code automatically).
- **Start every ops script with a standard header:** `#!/usr/bin/env bash`, `set -euo pipefail`, `shopt -s nullglob`, and an `EXIT` trap for temp/lock cleanup.
- **Stage atomically:** Write outputs and relative checksums inside a `mktemp -d` directory and `mv` them into place only after every check succeeds.
- **Lock down permissions:** Scripts executed by root or systemd timers must be owned by `root:root` with mode `0750` or `0755` — never `0777` or `0666`.
- **Use `systemd` timers + `OnFailure=`** (or `flock`) in production so non-zero exit codes immediately page on-call instead of getting buried in cron mail.
