# Stage 1 · Discover — Special Bits, POSIX ACLs & Sudo Security

Standard `rwxr-xr-x` permissions break down quickly on multi-team servers: you either over-share (`chmod 777`) or accidentally lock out teammates and auditors. Production Linux solves this with **special directory bits**, **POSIX ACLs**, and **least-privilege `/etc/sudoers.d/` drop-ins**.

## Core Mental Model (4 Concepts You Must Own Cold)

1. **Special Directory Bits (`setgid` = `2000`, `sticky` = `1000`)**
   - **`setgid` (`chmod 2770` / `g+s`) on a directory:** Every new file or subdirectory created inside automatically inherits the **directory's group** instead of the creator's private primary group. Essential for team collaboration folders.
   - **`sticky` (`chmod 1770` / `+t`, or `3770` with `setgid`) on a directory:** Even when multiple users have write permission to the directory, a user can **only delete or rename files they own** (like `/tmp`). Prevents teammates from deleting each other's uploads.
2. **POSIX ACLs (`setfacl` / `getfacl`) & Default ACLs (`d:`)**
   - ACLs let you grant a specific user or second group (like a read-only compliance auditor) exact permissions **without** adding them to the main team group and **without** opening `other` (`o::---`).
   - **Access ACLs** apply to the directory/file right now (`setfacl -m u:alice:rx dir`).
   - **Default ACLs** (`-m d:...`) on a directory are automatically inherited by every **new** file and subdirectory created inside it later.
3. **The ACL `mask::` Gotcha (Why `chmod` Breaks ACLs)**
   - On any file or directory with extended ACLs, the `mask::` entry acts as the **maximum effective permission ceiling** for all named users and groups.
   - Running `chmod` (such as `chmod 700`) on an ACL-enabled directory silently rewrites `mask::---`! When you run `getfacl`, the ACL entry still looks present (`user:auditor:r-x`), but `#effective:---` reveals the kernel is denying access!
4. **Least-Privilege `/etc/sudoers.d/` Drop-Ins**
   - Never edit `/etc/sudoers` directly for app/team rules — place a drop-in file in `/etc/sudoers.d/<name>` owned `root:root`, mode `0440`, and validate with `visudo -cf /etc/sudoers.d/<name>` and `visudo -c`.
   - Grant **exact absolute command paths** only — never `ALL`, wildcards, or shell binaries.
   - **Privilege escalation check:** Any script allowed via `sudo` as `root` **must** be owned by `root:root` and **not** writable by group or others (`0755` or `0750`). Otherwise the sudo user can simply edit the script to spawn a root shell.

## Quick Atomic Inspections (Run on Your VM)

### 1. Inspect the sticky bit on `/tmp`
```bash
ls -ld /tmp && stat -c '%a %U:%G %n' /tmp
```
- **What to read:** Notice the trailing `t` in `drwxrwxrwt` and the leading `1` in octal `1777` (sticky bit).

### 2. Inspect POSIX ACLs and effective mask
```bash
getfacl -p /tmp
```
- **What to read:** `user::`, `group::`, `other::` lines mirror classic permissions. When extended ACLs exist, `mask::` and `#effective:` appear here too.

### 3. Check your current sudo rules and verify sudoers syntax
```bash
sudo visudo -c && sudo -l
```
- **What to read:** `parsed OK` confirms zero syntax errors across `/etc/sudoers` and `/etc/sudoers.d/*`.

### 4. Inspect a user's group memberships
```bash
id
```
- **What to read:** Compare `gid=` (primary group) with `groups=` (supplementary groups such as `wheel`).
