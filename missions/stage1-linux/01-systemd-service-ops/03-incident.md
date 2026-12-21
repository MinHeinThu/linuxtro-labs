# Stage 4 · On-Call Incident Ticket — `lt-pulse` Service Outage

> Severity: P1 · Internal Health API Unreachable
> Host: This Rocky Linux VM | Scope: `lt-pulse.service`, `/etc/lt-pulse/`, `/opt/lt-pulse/`

## Symptom
After a recent maintenance change, `lt-pulse.service` is failing and monitoring checks against `http://127.0.0.1:8081/health` are failing to connect.

## Acceptance Criteria (Required to Close Ticket)
1. `lt-pulse.service` is `active (running)` and `enabled` for reboot persistence.
2. The running process executes as dedicated non-root user `ltpulse` (running as `root` fails security audit).
3. Automatic crash recovery is enabled (`Restart=on-failure` or `always`).
4. `http://127.0.0.1:8081/health` returns HTTP `200` with `"status": "ok"` and `"env": "production"`.
5. No world-writable permissions exist on the application script or environment config file.

## Rules
- Investigate the real system using `systemctl`, `journalctl`, `ls -la`, and `ss -tlnp`.
- When repaired, run: `sudo lt-lab check 01-systemd-service-ops`
