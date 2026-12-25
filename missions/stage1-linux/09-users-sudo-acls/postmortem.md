# Post-Mortem — `09-users-sudo-acls`

## Root Cause Summary (Stage 4 Incident)

Four compounding permission and privilege-boundary failures caused the outage and audit findings:

1. **ACL `mask::---` Lockout + Lost `setgid` (`/srv/lt_acl_inc/deploy-stage`)**
   - Running `chmod 700` on an ACL-enabled directory does two silent things: it clears the `setgid` bit (`2000`) **and** sets the POSIX ACL `mask::` entry to `---`.
   - Even though `getfacl` still displays `user:lt_inc_audit:r-x` and `group:lt_inc_devs:rwx`, the kernel intersects them with `mask::---` (`#effective:---`), locking out both teammates and the compliance auditor.
   - Because `release-notes.txt` had been created before `setgid`/default ACLs were intact, its ownership (`lt_inc_dev1:lt_inc_dev1`) and mode (`0600`) also needed explicit repair.
2. **Missing Sticky Bit & World-Writable Intake (`/srv/lt_acl_inc/shared-intake`)**
   - Mode `0777` gave every local user read/write/delete rights and lacked the sticky bit (`+t`), allowing teammates to delete each other's staging artifacts. Changing to `root:lt_inc_devs` mode `3770` enforces group inheritance, owner-only deletion, and zero `other` access.
3. **Writable Root-Sudo Target Script (`/srv/lt_acl_inc/bin/promote-release.sh`)**
   - Allowing a non-root user to run a script via `sudo` as `root` while that script is owned by a non-root user or mode `0777` is an immediate local root privilege escalation (any user can overwrite the script body before invoking `sudo`). Target binaries/scripts must be `root:root` and `0755` or `0750`.
4. **Sudoers Typo & Leftover Shell Escape (`/etc/sudoers.d/lt-inc-deploy`)**
   - The rule contained a typo (`promote-relase.sh` instead of `promote-release.sh`), breaking legitimate automation, while also granting `, /usr/bin/bash` with `NOPASSWD`, handing out an unrestricted root shell.

## Production Prevention Checklist

- **Always run `getfacl -p` (not just `ls -ld`)** whenever you see a `+` suffix in `ls -l` (e.g., `drwxrws---+`) — and check `#effective:` next to every ACL entry.
- **Apply `chmod` before `setfacl`**, or explicitly set `m::rwx` when updating ACLs, so `chmod` never silently zeroes out the ACL mask.
- **Never edit `/etc/sudoers` directly:** manage scoped files in `/etc/sudoers.d/` (`root:root`, `0440`) and gate every change with `visudo -cf` in CI/Ansible.
- **Audit sudo targets as strictly as sudoers rules:** verify parent directory and target script ownership (`root:root`) and non-writable modes (`0755`/`0750`) so `sudo` rules cannot be turned into root shells.
- **Test access as the real unprivileged user** (`runuser -u <user> -- ...`), including **negative tests** (confirming disallowed writes, deletions, and unauthorized `sudo` commands are actually denied by the kernel).
