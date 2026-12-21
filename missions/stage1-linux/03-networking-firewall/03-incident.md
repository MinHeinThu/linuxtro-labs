# Stage 4 · On-Call Incident Ticket — `api.lt-lab.local:8082` Unreachable

> Severity: P1 · Network Reachability Failure
> Host: This Rocky Linux VM | Scope: `lt-netapp.service`, `/etc/lt-netapp/`, `/etc/hosts`, `firewalld`

## Symptom
Clients trying to reach `http://api.lt-lab.local:8082/health` are timing out or getting connection refused, even though the team says the app process appears to be running on the server.

## Acceptance Criteria (Required to Close Ticket)
1. `firewalld.service` remains **active and running** (disabling the firewall fails security audit).
2. TCP port `8082/tcp` is allowed in BOTH active runtime and permanent `firewalld` rules (and `ssh` remains allowed).
3. `lt-netapp.service` is active, enabled, and listening on all interfaces (`0.0.0.0:8082` or `*:8082`), NOT loopback-only.
4. `getent hosts api.lt-lab.local` resolves to this VM's real primary non-loopback IPv4 address.
5. `curl -sf http://api.lt-lab.local:8082/health` returns HTTP `200` with `"status": "ok"`.

## Rules
- Investigate systematically across all 4 network layers (`getent`, `ip -4 -br addr`, `ss -tlnp`, `firewall-cmd --list-all`).
- When repaired, run: `sudo lt-lab check 03-networking-firewall`
