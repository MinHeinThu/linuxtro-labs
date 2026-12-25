# Stage 4 · On-Call Incident Ticket

> **Severity:** SEV-2 (Multi-Team Access Outage + Security Audit Failure)  
> **Service:** Release Staging Workspace & Deployment Privilege Policy  
> **Environment:** `/srv/lt_acl_inc/` and `/etc/sudoers.d/lt-inc-deploy`

## Observable Symptoms

After an urgent weekend permissions hotfix on this host, four production alerts fired simultaneously:

1. **Developer collaboration broken:** `lt_inc_dev2` receives `Permission denied` when attempting to read or update files inside `/srv/lt_acl_inc/deploy-stage` (including `/srv/lt_acl_inc/deploy-stage/release-notes.txt`), and newly created files fail to inherit the `lt_inc_devs` team group.
2. **Compliance auditor locked out:** `lt_inc_audit` receives `Permission denied` trying to list or read files in `/srv/lt_acl_inc/deploy-stage`.
3. **Shared intake integrity & security alert:** In `/srv/lt_acl_inc/shared-intake`, teammates can delete files owned by other users, and a host security scan flagged overly broad permissions on the directory.
4. **Deployment sudo failure & privilege-escalation alert:** `lt_inc_ops` fails when running `sudo -n /srv/lt_acl_inc/bin/promote-release.sh`, while the security scanner flagged both `/etc/sudoers.d/lt-inc-deploy` and `/srv/lt_acl_inc/bin/promote-release.sh` as high-risk privilege-escalation findings.

## Environment Scope

- Team users/groups (already provisioned):
  - Developers: `lt_inc_dev1`, `lt_inc_dev2` (group `lt_inc_devs`)
  - Compliance auditor: `lt_inc_audit` (must **not** be added to `lt_inc_devs`)
  - Deployment operator: `lt_inc_ops` (group `lt_inc_ops`, must **not** be in `wheel` or `lt_inc_devs`)
- Workspace paths:
  - `/srv/lt_acl_inc/deploy-stage/` (contains `release-notes.txt`)
  - `/srv/lt_acl_inc/shared-intake/` (contains `dev1-artifact.txt`)
  - `/srv/lt_acl_inc/bin/promote-release.sh`
  - `/srv/lt_acl_inc/run/`
- Sudoers drop-in: `/etc/sudoers.d/lt-inc-deploy`

## Acceptance Criteria

Investigate and remediate all access-control and security defects so that:

1. **Team Collaboration Restored (`/srv/lt_acl_inc/deploy-stage`):**
   - Owned `root:lt_inc_devs`, `setgid` enabled, zero `other` permissions (`o::---`).
   - Both `lt_inc_dev1` and `lt_inc_dev2` can read and modify existing files (`release-notes.txt`) and newly created files (which inherit group `lt_inc_devs` and group write access).
2. **Read-Only Auditor Access Restored (`/srv/lt_acl_inc/deploy-stage`):**
   - `lt_inc_audit` remains outside `lt_inc_devs`, can read existing (`release-notes.txt`) and newly created files in `/srv/lt_acl_inc/deploy-stage`, and **cannot** write or delete anything there.
3. **Hardened Sticky-Bit Intake (`/srv/lt_acl_inc/shared-intake`):**
   - Owned `root:lt_inc_devs`, `setgid` + `sticky` bit enabled (`3770`), zero `other` permissions.
   - `lt_inc_dev1` and `lt_inc_dev2` can create files there, neither can delete the other's files (`dev1-artifact.txt` remains intact), and `lt_inc_audit` / others have zero access.
4. **Least-Privilege Sudo & Target Script Hardening:**
   - `/srv/lt_acl_inc/bin/promote-release.sh` is owned `root:root`, executable, and **not** writable by group or others.
   - `/etc/sudoers.d/lt-inc-deploy` is owned `root:root`, mode `0440` (or `0400`), passes `visudo -cf` and `visudo -c`, permits `lt_inc_ops` to execute **only** `/srv/lt_acl_inc/bin/promote-release.sh` with `NOPASSWD` as `root`, and denies shell escapes (`/usr/bin/bash`, `/usr/bin/id`).
5. **Verified Live Promotion:** Execute `/srv/lt_acl_inc/bin/promote-release.sh` via `sudo` as `lt_inc_ops` so `/srv/lt_acl_inc/run/promote.log` records a verified root promotion entry.
