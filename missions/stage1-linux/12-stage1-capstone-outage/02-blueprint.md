# Stage 2 · Blueprint — Build the 5-Layer Production Web Stack

> **VM Safety Rule:** NEVER touch host `/dev/vda`, `/dev/sda`, `/etc/fstab`, `/etc/nginx/nginx.conf`, or disable SELinux/firewalld.

## Workspace Pre-Seeded on Your VM

- Isolated loopback PV image: `/var/tmp/lt_cap_pv.img` (128 MiB raw image)
- Seed catalog file: `/srv/lt_cap/seed/release-catalog.json`
- Python backend script: `/srv/lt_cap/bin/cap-api.py` (reads `/srv/lt_cap/data/release-catalog.json` and listens on `127.0.0.1:18080`)
- Static status page: `/srv/lt_cap/www/index.html`
- Dedicated unprivileged service user: `lt_cap_svc`
- Reports directory: `/srv/lt_cap/reports/`

## Requirements Specification

Build all 5 integrated layers from the bottom up:

1. **Layer 1 · Isolated LVM Storage (`/srv/lt_cap/data`)**
   - Attach `/var/tmp/lt_cap_pv.img` to a free loop device (`losetup -f --show`), initialize it as a Physical Volume (`pvcreate`), create Volume Group `vg_ltcap`, and create Logical Volume `lv_ltcap_data` (at least `80M`).
   - Format `/dev/vg_ltcap/lv_ltcap_data` as `ext4` and mount it at `/srv/lt_cap/data` (do **not** edit `/etc/fstab`).
   - Copy `/srv/lt_cap/seed/release-catalog.json` to `/srv/lt_cap/data/release-catalog.json` (preserving readable permissions for `lt_cap_svc`).

2. **Layer 2 · Backend Systemd Service (`lt-cap-api.service`)**
   - Create `/etc/systemd/system/lt-cap-api.service` running `/usr/bin/python3 /srv/lt_cap/bin/cap-api.py` as `User=lt_cap_svc` with `Restart=on-failure`.
   - Reload systemd, enable and start `lt-cap-api.service`, and verify `curl -fsS http://127.0.0.1:18080/api/catalog` returns HTTP `200` with `"lt-cap-v1-verified"`.

3. **Layer 3 · Nginx Reverse Proxy on Port `8088` + SELinux Enforcing**
   - Keep SELinux **`Enforcing`**.
   - Create `/etc/nginx/conf.d/lt-cap.conf` listening on port `8088`:
     - `location = /` serves `/srv/lt_cap/www` (`index.html`).
     - `location /api/` proxies to `http://127.0.0.1:18080`.
   - Label TCP port `8088` as `http_port_t` (`semanage port`), label `/srv/lt_cap/www` as `httpd_sys_content_t` (`semanage fcontext` + `restorecon`), and enable SELinux boolean `httpd_can_network_connect`.
   - Validate with `nginx -t`, enable and start `nginx.service`, and verify both `http://127.0.0.1:8088/` and `http://127.0.0.1:8088/api/catalog` return HTTP `200`.

4. **Layer 4 · Firewalld Least Privilege**
   - Keep `firewalld.service` active.
   - Allow `8088/tcp` both permanently and at runtime (`firewall-cmd --permanent --add-port=8088/tcp && firewall-cmd --reload`).
   - Keep backend port `18080/tcp` **closed** in `firewalld`.

5. **Layer 5 · Production-Safe Ops Healthcheck (`/srv/lt_cap/bin/cap-healthcheck.sh`)**
   - Executable Bash script (`0755`, NOT world-writable), passes `bash -n`, uses `set -euo pipefail` and an `EXIT` trap cleaning up `mktemp -d /var/tmp/lt_cap_tmp.XXXXXX`.
   - Accepts optional `$1` URL defaulting to `http://127.0.0.1:8088/api/catalog`.
   - Fetches the URL with `curl -fsS`, verifies the response contains `lt-cap-v1-verified`, confirms `/srv/lt_cap/data` is mounted, computes `sha256sum` of `/srv/lt_cap/data/release-catalog.json`, stages output in the temp dir, and writes `<UTC-timestamp> OK catalog_sha256=<hash>` to `/srv/lt_cap/reports/health-status.txt`.
   - Must exit **non-zero** (and leave zero leaked temp dirs) if the endpoint is unreachable or unhealthy.
   - Run `/srv/lt_cap/bin/cap-healthcheck.sh` once so `/srv/lt_cap/reports/health-status.txt` is populated.

## Tool Palette (No Copy-Paste Solution)

- LVM: `losetup -f --show`, `pvcreate`, `vgcreate`, `lvcreate`, `mkfs.ext4`, `mount`
- Systemd: `/etc/systemd/system/lt-cap-api.service`, `systemctl daemon-reload`, `systemctl enable --now`
- Nginx & SELinux: `nginx -t`, `semanage port`, `semanage fcontext`, `restorecon -Rv`, `setsebool -P httpd_can_network_connect on`
- Firewalld: `firewall-cmd --permanent --add-port=8088/tcp`, `firewall-cmd --reload`
- Verification: `curl -fsS`, `sudo lt-lab check 12-stage1-capstone-outage`
