# Stage 4 · On-Call Incident Ticket

> **Severity:** SEV-2 (Monitoring Blind Spot + Ops Maintenance Failure)  
> **Service:** Nightly Error Rollup Maintenance Job (`ops-rollup.sh`)  
> **Environment:** `/srv/lt_bashops/incident/`

## Observable Symptoms

1. The nightly rollup job `/srv/lt_bashops/incident/ops-rollup.sh` keeps reporting **green (exit 0)** in automation, yet the production summary at `/srv/lt_bashops/incident/out/daily-rollup.txt` is stale, incomplete, or missing altogether.
2. Operators noticed leftover temporary directories accumulating under `/var/tmp/lt_bashops_inc_tmp.*` and a lock file `/var/tmp/lt_bashops_inc.lock` remaining on disk after runs.
3. Security audit flagged `/srv/lt_bashops/incident/ops-rollup.sh` during a routine host permission scan.
4. Manual verification of `/srv/lt_bashops/incident/out/daily-rollup.txt.sha256` fails.

## Environment Scope

- Maintenance script: `/srv/lt_bashops/incident/ops-rollup.sh`
- Compressed service logs: `/srv/lt_bashops/incident/logs/` (`*.log.gz`)
- Output directory: `/srv/lt_bashops/incident/out/`
- Runtime temp & lock path prefix: `/var/tmp/lt_bashops_inc*`

## Acceptance Criteria

Repair `/srv/lt_bashops/incident/ops-rollup.sh`, clean up stale runtime artifacts, and execute it against `/srv/lt_bashops/incident/logs` -> `/srv/lt_bashops/incident/out` so all of the following hold true:

1. **Secure & Strict Script:** `/srv/lt_bashops/incident/ops-rollup.sh` passes `bash -n`, is executable, is **not** world-writable, enables strict mode (`set -euo pipefail`), and registers an `EXIT` trap for cleanup.
2. **Accurate Production Rollup:** Running `ops-rollup.sh <SRC_DIR> <OUT_DIR>` reads every `*.log.gz` file in `<SRC_DIR>` (including paths and filenames containing spaces) and writes `<OUT_DIR>/daily-rollup.txt` sorted alphabetically by basename:
   - One line per log file: `<filename>: <error_count>` (number of lines containing `ERROR`, including `0` for healthy logs with no errors).
   - Final line: `TOTAL_ERRORS: <sum>`
3. **Verifiable Checksum:** Writes `<OUT_DIR>/daily-rollup.txt.sha256` so `(cd "<OUT_DIR>" && sha256sum -c daily-rollup.txt.sha256)` succeeds.
4. **Loud Failure on Errors (No False Greens):** Exits **non-zero** (with diagnostics to stderr) when arguments are missing, `<SRC_DIR>` does not exist, `<SRC_DIR>` has no `*.log.gz` files, or any `*.log.gz` archive is corrupted — and never writes a partial `daily-rollup.txt` on failure.
5. **Zero Runtime Leaks:** Neither `/var/tmp/lt_bashops_inc.lock` nor any `/var/tmp/lt_bashops_inc_tmp.*` staging directory remains on disk after either a successful run or a failed run.
6. **Live Output Verified:** `/srv/lt_bashops/incident/out/daily-rollup.txt` and its `.sha256` reflect the current logs in `/srv/lt_bashops/incident/logs/`.
