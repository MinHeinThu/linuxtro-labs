# Stage 2 · Blueprint — Build a Production Ops Backup Script

Your team needs a reliable, cron-safe backup script for application data that survives filenames with spaces, enforces archive retention, verifies checksums, fails loudly on bad inputs, and never leaks temporary files.

## Workspace Pre-Seeded on Your VM

- Source data: `/srv/lt_bashops/app-data/` (contains production files and subdirectories — **some with spaces in their names**)
- Backup destination: `/srv/lt_bashops/backups/` (pre-seeded with 4 older `backup-*.tar.gz` archives and `.sha256` files)
- Run log directory: `/srv/lt_bashops/logs/`
- Target script path: `/srv/lt_bashops/bin/lt-backup.sh`

## Requirements Specification

Build `/srv/lt_bashops/bin/lt-backup.sh` from scratch to meet every requirement below:

1. **Shebang, Permissions & Strict Mode**
   - Use `#!/usr/bin/env bash` and enable strict mode (`set -euo pipefail`).
   - Make the script executable (`chmod 755`), and ensure it is **not** world-writable.
   - Must pass `bash -n /srv/lt_bashops/bin/lt-backup.sh` with zero syntax errors.
   - Do not use `eval` or disable error handling globally (`set +e` / `set +u`).

2. **Arguments & Input Validation**
   - Usage: `/srv/lt_bashops/bin/lt-backup.sh <SRC_DIR> <DEST_DIR> [KEEP_COUNT]`
   - `KEEP_COUNT` is optional and defaults to `3`.
   - Exit **non-zero** and print an error message to **stderr** (`>&2`) if:
     - Fewer than 2 arguments are provided,
     - `<SRC_DIR>` does not exist or is not a directory, or
     - `KEEP_COUNT` is not a positive integer (`>= 1`).
   - Create `<DEST_DIR>` automatically if it does not yet exist.

3. **Temp Staging & `EXIT` Trap Cleanup**
   - Create a temporary staging directory under `/var/tmp` with `mktemp -d /var/tmp/lt_bashops_tmp.XXXXXX`.
   - Register an `EXIT` trap (`trap cleanup EXIT`) that always removes the temporary staging directory on both normal exit and errors.
   - Build the `.tar.gz` archive and its `.sha256` file inside the temporary directory first, then move both into `<DEST_DIR>` so partial files never appear in `<DEST_DIR>`.

4. **Space-Safe Archiving & Verifiable Checksum**
   - Handle spaces safely in `<SRC_DIR>`, `<DEST_DIR>`, and all filenames inside `<SRC_DIR>`.
   - Name each archive `backup-YYYYMMDD-HHMMSS.tar.gz` (matching `backup-*.tar.gz`).
   - Generate a companion checksum file `<archive-name>.sha256` containing the relative archive filename (not the `/var/tmp/...` staging path) so running `(cd "<DEST_DIR>" && sha256sum -c "<archive-name>.sha256")` succeeds.

5. **Retention Pruning**
   - Keep only the newest `KEEP_COUNT` archives matching `backup-*.tar.gz` in `<DEST_DIR>`.
   - Delete older `backup-*.tar.gz` archives **and** their companion `.sha256` files.
   - Must succeed cleanly (exit `0`) even when `<DEST_DIR>` has fewer than or equal to `KEEP_COUNT` archives.

6. **Audit Log & Live Run**
   - Append a log line to `/srv/lt_bashops/logs/backup.log` on success containing a timestamp, `OK`, and the archive filename (e.g., `2026-12-26T05:00:00Z OK backup-20261226-050000.tar.gz`).
   - Run your script against `/srv/lt_bashops/app-data` and `/srv/lt_bashops/backups` (default keep count `3`) and verify the resulting archives, checksum, and log entry.

## Tool Palette (No Copy-Paste Solution)

- Syntax & tracing: `bash -n`, `bash -x`
- Strict mode & safety: `set -euo pipefail`, `shopt -s nullglob`, `trap cleanup EXIT`
- Archiving & integrity: `mktemp -d`, `tar -czf ... -C ... .`, `sha256sum`, `sha256sum -c`
- Input validation: `[[ $# -lt 2 ]]`, `[[ ! -d "$SRC_DIR" ]]`, `[[ ! "$KEEP_COUNT" =~ ^[1-9][0-9]*$ ]]`
- Retention slicing: Bash arrays `archives=( "$DEST_DIR"/backup-*.tar.gz )` and slice `${archives[@]:0:remove_count}`
- Verification: `sudo lt-lab check 08-bash-ops-scripting`
