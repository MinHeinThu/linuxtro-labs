# Stage 2 · Build From Blueprint — `lt-pulse.service`

## Scenario
An internal health API script has been staged at `/opt/lt-pulse/server.py`.
It reads `PORT` and `APP_ENV` from environment variables and serves `GET /health` on `127.0.0.1:<PORT>` returning JSON.

Your job is to deploy it from scratch as a **production-grade `systemd` service**.

## Acceptance Criteria (Build Spec)

1. **Dedicated System User:**
   - Create a non-root system user named `ltpulse` with a non-login shell (`/sbin/nologin`).
2. **Environment File:**
   - Create `/etc/lt-pulse/pulse.env` containing `PORT=8081` and `APP_ENV=production`.
   - Ensure neither the app script nor the env file is world-writable (`o-w`).
3. **Systemd Unit (`/etc/systemd/system/lt-pulse.service`):**
   - `After=network.target`
   - `User=ltpulse` (must NOT run as `root`)
   - `EnvironmentFile=/etc/lt-pulse/pulse.env`
   - `ExecStart=/usr/bin/python3 /opt/lt-pulse/server.py`
   - `Restart=on-failure` (auto-recover on crash)
   - `WantedBy=multi-user.target` and **enabled** so it starts on boot.
4. **Live Health Verification:**
   - `lt-pulse.service` is `active (running)` and owned by user `ltpulse`.
   - `curl -sS http://127.0.0.1:8081/health` returns HTTP `200` with `"status": "ok"` and `"env": "production"`.

## Tool Palette (No Copy-Paste Solution — Use `man <tool>` If Needed)
- Users & Permissions: `useradd`, `id`, `chmod`, `chown`
- Editor: `vi` or `nano`
- Systemd & Logs: `systemctl daemon-reload`, `systemctl enable --now`, `systemctl status`, `journalctl -u lt-pulse`
- Verify: `ps -o user,pid,cmd -p <PID>`, `ss -tlnp`, `curl -i http://127.0.0.1:8081/health`
