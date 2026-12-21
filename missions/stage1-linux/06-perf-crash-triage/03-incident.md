# Stage 4 · On-Call Incident Ticket — `lt-worker.service` Crash-Looping

> Severity: P1 · Worker Service Repeatedly Killed / Metrics Down
> Host: This Rocky Linux VM | Scope: `lt-worker.service`, `/etc/lt-worker/`, `/var/tmp/lt_worker/`, cgroups v2 limits

## Symptom
`lt-worker.service` fails immediately on startup and `http://127.0.0.1:8086/metrics` is unreachable. Operations also requires strict CPU and memory caps so the worker cannot exhaust host resources.

## Acceptance Criteria (Required to Close Ticket)
1. `lt-worker.service` is `active (running)` and `enabled` (no OOM-kills or crash loops).
2. `MemoryMax` is set to a safe finite limit between **64 MiB and 256 MiB** (setting `infinity` fails resource-governance audit).
3. `CPUQuota` is set and **<= 50%** (leaving CPU uncapped fails audit).
4. `TasksMax` is set and **<= 128**.
5. `curl -sf http://127.0.0.1:8086/metrics` returns HTTP `200` with `"status": "ok"` and `"mode": "steady"`, and `/var/tmp/lt_worker/heartbeat` is updating.

## Rules
- Diagnose why it is being killed AND what files/directories it expects using `systemctl status`, `journalctl -u lt-worker`, `systemctl cat lt-worker`, and `strace`.
- When repaired, run: `sudo lt-lab check 06-perf-crash-triage`
