# Stage 4 · On-Call Incident Ticket

> **Severity:** SEV-1 (Bastion SSH Daemon Down + Compliance Audit Failure)  
> **Service:** Isolated Bastion SSH Service (`lt-sshd-inc.service` on `127.0.0.1:2223`)  
> **Scope:** `/etc/ssh/lt-sshd-inc/`, `/etc/systemd/system/lt-sshd-inc.service`, `/home/lt_inc_ssh/`  
> **Safety:** Do **NOT** touch host `sshd.service` or `/etc/ssh/sshd_config` on port `22`.

## Observable Symptoms

1. The isolated bastion service `lt-sshd-inc.service` fails to start and is not listening on `127.0.0.1:2223`.
2. Even after getting the daemon running, automated deployments attempting key-based SSH login as `lt_inc_ssh` using `/srv/lt_ssh_inc/keys/lt_inc_ssh_ed25519` on port `2223` are rejected.
3. A security compliance scan of `/etc/ssh/lt-sshd-inc/sshd_config` reported multiple critical hardening violations in the effective SSH configuration (root login, password/keyboard-interactive auth, X11 forwarding, and retry limits), even though the main config file looks hardened on a quick glance.

## Environment Scope

- Systemd unit: `lt-sshd-inc.service`
- Config root: `/etc/ssh/lt-sshd-inc/` (main config `/etc/ssh/lt-sshd-inc/sshd_config` and host key `/etc/ssh/lt-sshd-inc/ssh_host_ed25519_key`)
- Target bind address: `127.0.0.1:2223` (`PidFile /run/lt-sshd-inc.pid`)
- Authorized user & client key: `lt_inc_ssh` with key `/srv/lt_ssh_inc/keys/lt_inc_ssh_ed25519`
- Unauthorized user (must be denied): `lt_inc_denied` (has valid key `/srv/lt_ssh_inc/keys/lt_inc_denied_ed25519`)

## Acceptance Criteria

Investigate and repair all service, SELinux, permission, account, and configuration defects so that:

1. **Host & SELinux Safety:** Host `sshd.service` remains active on port `22` and SELinux remains **`Enforcing`**.
2. **Service Running & Isolated:** `lt-sshd-inc.service` is `active (running)` and `enabled`, listening strictly on `127.0.0.1:2223` with `PidFile /run/lt-sshd-inc.pid`, and passes `sshd -t -f /etc/ssh/lt-sshd-inc/sshd_config`.
3. **Effective Hardening Verified (`sshd -T`):** Effective runtime configuration enforces `port 2223`, `permitrootlogin no`, `pubkeyauthentication yes`, `passwordauthentication no`, `kbdinteractiveauthentication no`, `permitemptypasswords no`, `x11forwarding no`, `strictmodes yes`, `maxauthtries <= 3`, and `allowusers lt_inc_ssh`.
4. **Live Key-Only Access Restored:** Real SSH login using `/srv/lt_ssh_inc/keys/lt_inc_ssh_ed25519` to `lt_inc_ssh@127.0.0.1` on port `2223` succeeds.
5. **Unauthorized & Weak Auth Denied:** Real SSH login attempts for `lt_inc_denied` (even with its valid key), `root`, and password/keyboard-interactive authentication are all rejected on port `2223`.
