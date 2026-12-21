# Stage 2 · Build From Blueprint — Networked Service & Firewalld

## Scenario
An internal HTTP service script has been staged at `/opt/lt-netapp/server.py`.
It reads `BIND_HOST` and `PORT` from environment variables and exposes `GET /health`.

Your job is to publish it safely on your VM's primary IPv4 address on TCP port `8082`, resolve it via `api.lt-lab.local`, and open port `8082/tcp` persistently in `firewalld`.

## Acceptance Criteria (Build Spec)

1. **Service Configuration (`/etc/lt-netapp/netapp.env` & `/etc/systemd/system/lt-netapp.service`):**
   - Set `BIND_HOST=0.0.0.0` and `PORT=8082` in `/etc/lt-netapp/netapp.env`.
   - Create and enable `/etc/systemd/system/lt-netapp.service` running `/usr/bin/python3 /opt/lt-netapp/server.py` with `EnvironmentFile=/etc/lt-netapp/netapp.env` and `Restart=on-failure`.
   - Confirm `ss -tlnp` shows port `8082` bound on `0.0.0.0:8082` (or `*:8082`), NOT `127.0.0.1:8082`.
2. **Host Resolution (`/etc/hosts`):**
   - Map your VM's primary non-loopback IPv4 address (from `ip -4 -br addr`) to `api.lt-lab.local` in `/etc/hosts`.
3. **Firewalld (Must Stay Active):**
   - Keep `firewalld.service` active and running.
   - Allow `8082/tcp` **permanently** and reload `firewalld` (keep `ssh` allowed!).
4. **End-to-End Verification:**
   - `curl -sf http://api.lt-lab.local:8082/health` returns HTTP `200` with `"status": "ok"`.

## Tool Palette
- Network: `ip -4 -br addr`, `hostname -I`, `getent hosts api.lt-lab.local`, `ss -tlnp`, `curl -v`
- Firewall: `firewall-cmd --list-all`, `firewall-cmd --permanent --add-port=...`, `firewall-cmd --reload`
- Service: `systemctl daemon-reload`, `systemctl enable --now lt-netapp.service`
