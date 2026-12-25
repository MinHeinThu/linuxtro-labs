# Stage 1 · Discover — OpenSSH Hardening & Real-World Gotchas

Hardening SSH on a live server is one of the highest-stakes tasks in Linux operations: a single typo or missing SELinux port label can lock everyone out, while an unnoticed drop-in override can silently leave root password login wide open. In this mission, we **never touch host port `22` (`sshd.service`)** — all work runs on an isolated secondary `sshd` instance bound to `127.0.0.1`.

## Core Mental Model (5 Rules Every Linux Engineer Must Know)

1. **Validate Syntax (`sshd -t`) AND Effective Config (`sshd -T`)**
   - `sshd -t -f <config>` checks syntax and host key permissions before restarting.
   - `sshd -T -f <config>` prints the **actual merged runtime settings** after resolving all `Include` drop-ins.
2. **OpenSSH Uses "First Match Wins" (Not Last!)**
   - Unlike most Linux configs, OpenSSH applies the **first** value it reads for any directive.
   - On Rocky Linux 9/10, `Include .../conf.d/*.conf` near the top of `sshd_config` means a legacy file like `01-vendor.conf` with `PasswordAuthentication yes` **silently overrides** `PasswordAuthentication no` at the bottom of `sshd_config`! Always verify with `sshd -T`.
3. **SELinux Controls Non-Standard SSH Ports (`semanage port`)**
   - Under `SELinux Enforcing`, `sshd_t` may only bind to ports labeled `ssh_port_t` (port `22` by default).
   - Binding `sshd` to port `2222` or `2223` fails with `Permission denied` until you label the port with `semanage port -a -t ssh_port_t -p tcp <port>`. **Never** disable SELinux (`setenforce 0`) as a workaround.
4. **Strict Key Permissions & Locked Shadow Accounts**
   - Host private keys (`/etc/ssh/.../ssh_host_ed25519_key`) must be `root:root` and `0600`.
   - With `StrictModes yes`, a user's `~/.ssh` must be `0700` and `~/.ssh/authorized_keys` must be `0600`, owned by that user.
   - On Rocky Linux with `UsePAM yes`, a newly created user with `!!` (locked) in `/etc/shadow` is **rejected even for SSH key login**! Use `usermod -p '*' <user>` so password login stays disabled while key login works.
5. **Test Both Positive AND Negative Auth Over the Wire**
   - Always test an allowed key login, an unauthorized user (`AllowUsers`), and a password-only attempt (`ssh -o PreferredAuthentications=password -o PubkeyAuthentication=no ...`) to prove what the daemon actually accepts.

## Quick Atomic Inspections (Run on Your VM)

### 1. Audit the host SSH daemon's effective config (read-only)
```bash
sudo sshd -T | grep -E '^(port|permitrootlogin|passwordauthentication|pubkeyauthentication|kbdinteractiveauthentication|maxauthtries|x11forwarding)'
```
- **What to read:** Every line shows the final active setting in lowercase after `Include` files are merged.

### 2. Inspect which TCP ports SELinux allows `sshd_t` to bind
```bash
sudo semanage port -l | grep '^ssh_port_t'
```
- **What to read:** Only listed ports are permitted for `sshd` under `SELinux Enforcing`.

### 3. Verify host SSH is listening on port 22 (never disturb this!)
```bash
sudo ss -tlnp | grep ':22 '
```
- **What to read:** Confirm `sshd` owns `:22` so your remote session (`ssh lmslab`) stays untouched throughout this mission.

### 4. Inspect shadow account lock state (`!` vs `*`)
```bash
sudo getent shadow root | cut -d: -f1,2
```
- **What to read:** A leading `!` means locked; `*` means passwordless/non-loginable by password while allowing SSH key auth.
