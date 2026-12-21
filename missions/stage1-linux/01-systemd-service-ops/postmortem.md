# Post-Mortem — `01-systemd-service-ops`

## Root Cause Summary (Stage 4 Cold Incident)
Three realistic production faults were stacked together:
1. **Broken Unit Configuration:** `ExecStart` pointed to a non-existent file (`srv.py` instead of `server.py`), `User=root` violated least privilege, and `Restart=no` disabled crash recovery.
2. **Permission Mismatch:** Once switched to non-root `User=ltpulse`, `/opt/lt-pulse/server.py` was `0600 root:root`, causing Python to fail with `[Errno 13] Permission denied`.
3. **Config Drift:** `/etc/lt-pulse/pulse.env` had `PORT=8089` and `APP_ENV=staging`, so the service came up on the wrong port (immediately visible via `ss -tlnp`).

## Repeatable Triage Playbook (Service Down)
Whenever any Linux service is down, run these 5 checks in order:
1. `systemctl status <unit> --no-pager` — check active/failed/enabled state and `Main PID`.
2. `sudo journalctl -u <unit> -n 30 --no-pager` — read the exact crash error.
3. `systemctl cat <unit> --no-pager` — inspect `ExecStart`, `User`, `EnvironmentFile`, `Restart`, and drop-ins.
4. `ls -la <binary/script/env>` — verify the service `User` actually has read/execute access.
5. `sudo ss -tlnp` + `curl -i` — confirm the service listens on the expected IP:port and returns the expected payload.

## Production Prevention
- Version unit files in Git and validate with `systemd-analyze verify /etc/systemd/system/<unit>.service`.
- Always run application daemons as dedicated non-root system users (`User=`).
- Always run `systemctl daemon-reload` inside deployment automation (covered in Stage 2 Ansible).
