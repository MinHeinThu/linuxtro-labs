# Stage 1 · Discover — Systemd & Service Operations

> Time: 10 minutes | Goal: Learn the 4 core commands and exact fields to read whenever a Linux service fails.

## Mental Model

On a Linux server, background services (Nginx, PostgreSQL, APIs) are managed by **PID 1 (`systemd`)**:
- Custom service unit files live in `/etc/systemd/system/<name>.service`.
- Whenever you create or edit a unit file, you MUST run `sudo systemctl daemon-reload` — otherwise `systemd` keeps using the old config in memory.
- **Security rule:** Never run application services as `root`. Always create a dedicated non-login system user (e.g., `ltpulse` with `/sbin/nologin`).

## Atomic Inspection Commands (Run One by One on Your VM)

1. **Check service state and PID:**
   ```bash
   systemctl status sshd --no-pager
   ```
   - **What to read:** `Loaded:` (unit path + enabled/disabled), `Active:` (`active (running)` vs `failed`), and `Main PID:`.

2. **Read the full effective unit configuration:**
   ```bash
   systemctl cat sshd --no-pager
   ```
   - **What to read:** `[Unit]` (`After=network.target`), `[Service]` (`ExecStart=`, `User=`, `EnvironmentFile=`, `Restart=`), and `[Install]` (`WantedBy=multi-user.target`).

3. **Inspect logs for one specific service:**
   ```bash
   sudo journalctl -u sshd -n 15 --no-pager
   ```
   - **What to read:** Exact crash errors (`No such file or directory`, `Permission denied`, `Address already in use`) appear here.

4. **Check listening TCP ports and owning processes:**
   ```bash
   sudo ss -tlnp
   ```
   - **What to read:** `Local Address:Port` (`127.0.0.1:PORT` vs `0.0.0.0:PORT`) and the process name/PID in the rightmost `users:` column.

When ready, start Stage 2 (Build):
  sudo lt-lab start 01-systemd-service-ops
