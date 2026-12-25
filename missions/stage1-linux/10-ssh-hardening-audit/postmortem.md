# Post-Mortem — `10-ssh-hardening-audit`

## Root Cause Summary (Stage 4 Incident)

Five classic production OpenSSH & SELinux failure modes stacked together on `lt-sshd-inc.service` (`127.0.0.1:2223`):

1. **Host Key Permissions Too Open (`0644`)**
   - `/etc/ssh/lt-sshd-inc/ssh_host_ed25519_key` was world-readable (`0644`). OpenSSH refuses to load any private host key readable by group or others (`chmod 0600` required).
2. **Missing SELinux Port Label (`ssh_port_t` for TCP `2223`)**
   - Under `SELinux Enforcing`, `sshd_t` can only bind TCP ports labeled `ssh_port_t`. Without `semanage port -a -t ssh_port_t -p tcp 2223`, binding port `2223` fails with `Permission denied`. Disabling SELinux is never an acceptable fix.
3. **OpenSSH "First Match Wins" Drop-In Override (`01-vendor-legacy.conf`)**
   - Because `Include /etc/ssh/lt-sshd-inc/conf.d/*.conf` appeared near the top of `sshd_config`, the insecure directives in `01-vendor-legacy.conf` (`PermitRootLogin yes`, `PasswordAuthentication yes`, `KbdInteractiveAuthentication yes`, `X11Forwarding yes`, `MaxAuthTries 6`) silently won over the hardened directives at the bottom of `sshd_config`. Only `sshd -T` exposes the true effective configuration.
4. **OpenSSH `StrictModes` Failure (`0777` `.ssh` & `root`-owned `0666` `authorized_keys`)**
   - With `StrictModes yes`, `sshd` refuses public-key authentication if `~/.ssh` or `authorized_keys` is owned by the wrong user or writable by group/others (`chown -R user:user`, `chmod 700 ~/.ssh`, `chmod 600 ~/.ssh/authorized_keys`, `restorecon -RF`).
5. **Locked Shadow Account (`!` in `/etc/shadow`)**
   - On Rocky Linux with `UsePAM yes`, a locked account (`!` / `!!`) is rejected by `sshd` even when presenting a valid SSH key. Setting the password field to `*` (`usermod -p '*'`) keeps password login impossible while permitting key-based SSH login.

## Production Prevention Checklist

- **Always run `sshd -t` AND `sshd -T`** after every SSH configuration change — never assume the bottom of `sshd_config` wins over `sshd_config.d/*.conf` (e.g., `50-cloud-init.conf`).
- **Keep an active root SSH session open** whenever modifying host `sshd` on port `22`, and verify login in a **second** terminal before closing the first.
- **Label custom ports properly in SELinux (`semanage port -a -t ssh_port_t -p tcp <port>`)** instead of touching `SELINUX=enforcing`.
- **Automate SSH compliance checks** in CI/Ansible by asserting `sshd -T` output (`permitrootlogin no`, `passwordauthentication no`, `kbdinteractiveauthentication no`) and verifying negative login tests against staging hosts.
