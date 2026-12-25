# Discover: CLI Log & File Forensics

## Mental Model (10 Minutes)

When production breaks at 03:00 UTC, there is no GUI dashboard on a broken Linux server. You diagnose the outage by chaining small, sharp Unix text tools together over **standard streams**.

### 1. Three Standard Streams & Pipes
Every Linux process has three default file descriptors:
- `0` (`stdin`) — input into the command
- `1` (`stdout`) — normal output
- `2` (`stderr`) — error and diagnostic output

A pipe (`|`) connects **`stdout` only** to the next command's `stdin`. Errors printed to `stderr` bypass the pipe unless you merge them first with `2>&1` (redirect file descriptor 2 into wherever file descriptor 1 currently points).

### 2. The Core Forensic Toolkit
- **`find`**: Walks nested directory trees by file type (`-type f`), name (`-name '*.conf'`), size, age, or permission bits (`-perm -0002` finds world-writable files). Unlike `ls`, `find` automatically sees hidden dotfiles (`.env`, `.cache`).
- **`grep -E`**: Filters lines matching extended regular expressions (`-r` recursive, `-n` line numbers, `-i` case-insensitive, `-v` invert match).
- **`awk`**: Splits each line into numbered fields (`$1`, `$2`, ..., `$NF`). Use `awk` instead of raw `grep` whenever a pattern might collide with another column (for example, matching HTTP status `$5 >= 500 && $5 < 600` instead of accidentally matching `502ms` latency).
- **`cut`**: Fast column slicer for fixed single-character delimiters (`cut -d= -f2`).
- **`sort | uniq -c | sort -rn`**: The universal SRE frequency-ranking pipeline. `uniq` only collapses **adjacent** duplicates, so you must `sort` before `uniq -c`, then sort numerically in reverse (`-rn`).
- **`sed`**: Stream editor for inspecting slices (`sed -n '1,10p'`) and targeted in-place replacements (`sed -i 's/old/new/g' file`). Always preview **without** `-i` first so you never corrupt a production config.
- **`jq`**: Structured parser for JSON and JSON-Lines (`.jsonl`). Use `jq -r` (raw output) to strip JSON quotes when writing plain lists of IDs, and `select(...)` to filter objects cleanly.

### 3. First Rule of Forensics
**Never modify raw logs.** Collect evidence and write reports into a separate output directory first, then remediate broken configs or unsafe file permissions.

---

## Atomic Inspection Exercises (Run & Read Output)

Run these 4 tiny read-only commands on your VM to warm up before starting Build mode:

1. **Inspect streams (`stdout` vs `stderr` with `2>&1`)**
   ```bash
   ls /etc/hostname /does-not-exist 2>&1 | grep -E 'hostname|No such'
   ```
   *What to read:* Both `/etc/hostname` (from `stdout`) and the error line (from `stderr`) appear in `grep`'s output. Re-run without `2>&1` and notice the error bypasses `grep`.

2. **Filter structured columns with `awk`**
   ```bash
   awk -F: '$7 !~ /(nologin|false)$/ {print $1, $7}' /etc/passwd
   ```
   *What to read:* `-F:` sets the delimiter to `:`; `$7 !~ ...` filters out non-login accounts; `{print $1, $7}` prints only username and shell.

3. **Find files by type and name with `find`**
   ```bash
   find /etc/systemd/system -maxdepth 2 -type f -name '*.service'
   ```
   *What to read:* `-type f` matches only regular files (ignoring symlinks, whose mode bits always display as `rwxrwxrwx`).

4. **Filter JSON-Lines cleanly with `jq -r`**
   ```bash
   printf '{"svc":"api","code":502}\n{"svc":"db","code":200}\n' | jq -r 'select(.code >= 500) | .svc'
   ```
   *What to read:* Only `api` is printed, with no surrounding quotes (`-r`).
