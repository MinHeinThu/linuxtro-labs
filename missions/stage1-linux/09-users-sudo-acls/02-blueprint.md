# Stage 2 · Blueprint — Multi-Team Shared Folders, ACLs & Least-Privilege Sudo

You are provisioning access controls on a shared bare-metal application host for developers, a compliance auditor, and an operations engineer. Every permission must follow **least privilege** (zero `777` shortcuts, zero `NOPASSWD: ALL`).

## Workspace Pre-Seeded on Your VM

- Mission root: `/srv/lt_acl/` (mode `0755`)
- Root-owned maintenance script: `/srv/lt_acl/bin/reload-app.sh` (logs reloads to `/srv/lt_acl/run/last-reload.log`)
- Runtime log directory: `/srv/lt_acl/run/`

## Requirements Specification

Configure the users, groups, directories, POSIX ACLs, and sudoers drop-in to meet every requirement below:

1. **Groups & Users**
   - Create groups: `lt_devs` and `lt_ops`.
   - Create four local users (with `/bin/bash` login shell; you may use `-M -d /srv/lt_acl` to avoid cluttering `/home`):
     - `lt_dev1` — member of `lt_devs`
     - `lt_dev2` — member of `lt_devs`
     - `lt_auditor` — **not** in `lt_devs`, `lt_ops`, or `wheel`
     - `lt_ops1` — member of `lt_ops`, **not** in `lt_devs` or `wheel`

2. **Team Collaboration Directory (`/srv/lt_acl/releases`)**
   - Owner/group: `root:lt_devs`, mode: `2770` (`setgid` enabled, zero `other` permissions).
   - Configure both **access ACLs** and **default ACLs** on `/srv/lt_acl/releases`:
     - Group `lt_devs`: `rwx` (and default `d:g:lt_devs:rwx`) so new files created by `lt_dev1` automatically inherit group `lt_devs` and can be read and modified by `lt_dev2`.
     - User `lt_auditor`: read-only `r-x` (and default `d:u:lt_auditor:r-x`) so `lt_auditor` can read existing and future files/subdirectories **without** being able to write or delete.
     - Keep `other` locked at `---` (including default `d:o::---`) and ensure `mask::rwx` (and `d:m::rwx`).
   - Create an initial manifest file `/srv/lt_acl/releases/init-manifest.txt` **as `lt_dev1`** (with any non-empty content) to verify live inheritance.

3. **Sticky-Bit Shared Dropbox (`/srv/lt_acl/dropbox`)**
   - Owner/group: `root:lt_devs`, mode: `3770` (`setgid` + `sticky` bit enabled, zero `other` permissions).
   - Both `lt_dev1` and `lt_dev2` can create files inside `/srv/lt_acl/dropbox`, neither can delete the other's files, and `lt_auditor` / others have zero access.

4. **Least-Privilege Sudoers Drop-In (`/etc/sudoers.d/lt-ops-acl`)**
   - Owned `root:root`, mode `0440` (never writable by group or others).
   - Must pass `visudo -cf /etc/sudoers.d/lt-ops-acl` and `visudo -c`.
   - Allow `lt_ops1` to run **only** `/srv/lt_acl/bin/reload-app.sh` as `root` with `NOPASSWD` — deny all other commands (such as `/usr/bin/id`) and deny `lt_dev1` / `lt_auditor`.
   - Ensure `/srv/lt_acl/bin/reload-app.sh` remains owned `root:root` and not group/world-writable (`0755` or `0750`).
   - Run `/srv/lt_acl/bin/reload-app.sh` via `sudo` as `lt_ops1` at least once so `/srv/lt_acl/run/last-reload.log` records a valid reload.

## Tool Palette (No Copy-Paste Solution)

- Users & groups: `groupadd`, `useradd`, `usermod -aG`, `id`
- Special bits & ownership: `mkdir`, `chown`, `chmod 2770`, `chmod 3770`, `stat -c '%a %U:%G'`
- POSIX ACLs: `setfacl -m ...`, `setfacl -d -m ...`, `getfacl -p`
- Least-privilege sudo: `visudo -f /etc/sudoers.d/lt-ops-acl`, `visudo -cf`, `chmod 0440`
- Real-user testing: `runuser -u lt_dev1 -- ...`, `runuser -u lt_ops1 -- sudo -n ...`
- Verification: `sudo lt-lab check 09-users-sudo-acls`
