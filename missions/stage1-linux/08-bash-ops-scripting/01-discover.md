# Stage 1 · Discover — Production Bash Scripting Mental Model

A quick shell script that "worked on my laptop" can silently wipe directories, report false green backups, or leak temp files in production. Production Bash is not about clever one-liners — it is about **failing loudly**, **quoting defensively**, and **always cleaning up**.

## Core Mental Model (4 Rules That Prevent 90% of Outages)

1. **Strict Mode (`set -euo pipefail`)**
   - `-e` (`errexit`): stop immediately when a command returns a non-zero exit code.
   - `-u` (`nounset`): treat an unset variable (like a typo `$OUT_DR` instead of `$OUT_DIR`) as an immediate error instead of expanding to an empty string `""`.
   - `-o pipefail`: a pipeline (`cmd1 | cmd2`) fails if **any** stage fails — not just the last command. Without `pipefail`, `gzip -dc broken.gz | wc -l` exits `0` and silently hides corruption!
2. **Always Quote Expansions (`"$var"`)**
   - Unquoted `$var` undergoes **word splitting** and **glob expansion**. A filename like `Q4 Report 2026.csv` breaks into three bogus arguments (`Q4`, `Report`, `2026.csv`).
   - Never loop over `$(ls ...)`. Use shell globs (`for f in "$dir"/*.log; do`) with `shopt -s nullglob` or `find ... -print0 | while IFS= read -r -d '' f; do`.
3. **Clean Up with `trap ... EXIT`**
   - Temporary directories (`mktemp -d`) and lock files must be removed in a `cleanup()` function registered with `trap cleanup EXIT`.
   - Bash invokes the `EXIT` trap on normal exit, on error under `set -e`, and on termination signals — so failed runs never leave stale locks or full `/var/tmp` directories.
4. **Trace Before Guessing (`bash -n` and `bash -x`)**
   - `bash -n script.sh` checks syntax without executing anything.
   - `bash -x script.sh arg1 arg2` prints every expanded command (`+ ...`) right before Bash runs it, exposing unquoted spaces, empty variables, and unexpected exit codes immediately.

## Quick Atomic Inspections (Run on Your VM)

Run these 4 tiny commands to see how Bash behaves under the hood:

### 1. Observe how `pipefail` changes pipeline exit codes
```bash
bash -c 'false | true; echo "default=$?"'
```
```bash
bash -c 'set -o pipefail; false | true; echo "pipefail=$?"'
```
- **What to read:** Without `pipefail`, `false | true` exits `0` (failure hidden). With `pipefail`, it exits `1`.

### 2. Observe how `set -u` catches variable typos
```bash
bash -u -c 'OUT_DIR=/tmp; echo "$OUT_DR"'
```
- **What to read:** Bash aborts with `OUT_DR: unbound variable` instead of printing a blank path.

### 3. Observe word splitting vs. quoting
```bash
bash -c 'f="monthly report.csv"; printf "[%s]\n" $f; printf "---\n"; printf "[%s]\n" "$f"'
```
- **What to read:** Unquoted `$f` splits into `[monthly]` and `[report.csv]`. Quoted `"$f"` stays a single argument `[monthly report.csv]`.

### 4. Observe `bash -x` and `trap ... EXIT` on a failing run
```bash
bash -x -c 'set -e; tmp=$(mktemp -d /var/tmp/lt_demo.XXXXXX); trap "rm -rf -- \"$tmp\"" EXIT; false'
```
- **What to read:** Follow the `+` trace lines: even though `false` aborts the script, the `EXIT` trap still executes `rm -rf` and removes `$tmp`.
