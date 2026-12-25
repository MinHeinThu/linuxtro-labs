# Stage 2 · Blueprint — Hardened Secondary SSHD on Loopback Port 2222

> **Safety Rule:** NEVER edit `/etc/ssh/sshd_config`, `/etc/ssh/sshd_config.d/*`, or host `sshd.service` on port `22`. Build everything inside the isolated secondary instance below.

## Workspace Pre-Seeded on Your VM

- Isolated SSHD directory: `/etc/ssh/lt-sshd-lab/`
- Pre-generated Ed25519 host key: `/etc/ssh/lt-sshd-lab/ssh_host_ed25519_key` (`root:root`, `0600`)
- Pre-created unlocked lab users (`usermod -p '*'`):
  - `lt_ssh_admin` (authorized SSH admin user)
  - `lt_ssh_blocked` (must be **denied** SSH access, even though a valid keypair is already installed in `/home/lt_ssh_blocked/.ssh/authorized_keys` and `/srv/lt_ssh_lab/keys/lt_ssh_blocked_ed25519`!)
- Client key directory: `/srv/lt_ssh_lab/keys/`

## Requirements Specification

Configure, harden, and start an isolated `sshd` instance (`lt-sshd-lab.service`) meeting every requirement below:

1. **Isolated Hardened Config (`/etc/ssh/lt-sshd-lab/sshd_config`)**
   - Network & isolation:
     - `Port 2222`
     - `ListenAddress 127.0.0.1` (loopback only — must **not** bind `0.0.0.0`)
     - `PidFile /run/lt-sshd-lab.pid` (must **not** collide with `/run/sshd.pid`)
     - `HostKey /etc/ssh/lt-sshd-lab/ssh_host_ed25519_key`
   - Security hardening (all verified via `sshd -T -f /etc/ssh/lt-sshd-lab/sshd_config`):
     - `PermitRootLogin no`
     - `PubkeyAuthentication yes`
     - `PasswordAuthentication no`
     - `KbdInteractiveAuthentication no`
     - `PermitEmptyPasswords no`
     - `MaxAuthTries 3` (must be `<= 3`)
     - `X11Forwarding no`
     - `StrictModes yes`
     - `AllowUsers lt_ssh_admin`
   - Must pass `sshd -t -f /etc/ssh/lt-sshd-lab/sshd_config` cleanly.

2. **SELinux Enforcing + Port Labeling**
   - Keep SELinux in **`Enforcing`** mode (disabling SELinux fails grading).
   - Register TCP port `2222` with SELinux type `ssh_port_t` using `semanage port`.

3. **Isolated Systemd Service (`/etc/systemd/system/lt-sshd-lab.service`)**
   - Runs `/usr/sbin/sshd -D -f /etc/ssh/lt-sshd-lab/sshd_config` (with `ExecStartPre=/usr/sbin/sshd -t -f /etc/ssh/lt-sshd-lab/sshd_config`).
   - Enabled and `active (running)`, listening strictly on `127.0.0.1:2222`.

4. **Ed25519 Key-Only Access for `lt_ssh_admin`**
   - Generate an Ed25519 keypair (no passphrase for automated verification) at `/srv/lt_ssh_lab/keys/lt_ssh_admin_ed25519` (mode `0600`).
   - Install `/srv/lt_ssh_lab/keys/lt_ssh_admin_ed25519.pub` into `/home/lt_ssh_admin/.ssh/authorized_keys` with strict ownership (`lt_ssh_admin:lt_ssh_admin`), modes (`0700` on `.ssh`, `0600` on `authorized_keys`), and valid SELinux context (`restorecon`).
   - Verify live SSH login succeeds for `lt_ssh_admin` on `127.0.0.1:2222`, while `lt_ssh_blocked`, `root`, and password-based logins are rejected.

## Tool Palette (No Copy-Paste Solution)

- Config validation & audit: `sshd -t -f ...`, `sshd -T -f ...`
- SELinux port & context: `semanage port -a -t ssh_port_t -p tcp 2222`, `semanage port -l`, `restorecon -RF`, `getenforce`
- Systemd & sockets: `systemctl daemon-reload`, `systemctl enable --now lt-sshd-lab`, `ss -tlnp`, `journalctl -u lt-sshd-lab`
- Key generation & live test: `ssh-keygen -t ed25519 -N "" -f ...`, `ssh -i ... -p 2222 -o BatchMode=yes lt_ssh_admin@127.0.0.1 id -un`
- Verification: `sudo lt-lab check 10-ssh-hardening-audit`
