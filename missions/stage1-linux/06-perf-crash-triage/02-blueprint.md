# Stage 2 · Build From Blueprint — Cgroup-Confined Worker Service

## Scenario
A background worker daemon has been staged at `/opt/lt-worker/worker.py`.
It reads `/etc/lt-worker/worker.conf`, updates `/var/tmp/lt_worker/heartbeat`, and serves `GET /metrics` on `127.0.0.1:8086`.

Your job is to run it under `lt-worker.service` with strict **cgroups v2 resource limits** so it can never starve your Rocky Linux host.

## Acceptance Criteria (Build Spec)

1. **Config & Runtime Directory:**
   - Ensure `/etc/lt-worker/worker.conf` exists containing `WORKER_MODE=steady`.
   - Ensure `/var/tmp/lt_worker` directory exists.
2. **Systemd Unit with Cgroups v2 Limits (`/etc/systemd/system/lt-worker.service`):**
   - `ExecStart=/usr/bin/python3 /opt/lt-worker/worker.py`
   - `MemoryMax=128M` (must be between `64M` and `256M` — NOT unlimited!)
   - `CPUQuota=40%` (must be set and `<= 50%`)
   - `TasksMax=64` (must be set and `<= 128`)
   - `Restart=on-failure`, `WantedBy=multi-user.target`, enabled & active.
3. **Live Metrics Verification:**
   - `curl -sf http://127.0.0.1:8086/metrics` returns HTTP `200` with `"status": "ok"` and `"mode": "steady"`.
   - `/var/tmp/lt_worker/heartbeat` exists and is non-empty.

## Tool Palette
- Inspect cgroups: `systemctl show lt-worker -p MemoryMax -p CPUQuotaPerSecUSec -p TasksMax`, `systemd-cgtop`
- Debug crashes: `systemctl status lt-worker`, `journalctl -u lt-worker -n 25`, `strace -e trace=openat python3 /opt/lt-worker/worker.py`
- Verify: `curl -sf http://127.0.0.1:8086/metrics`
