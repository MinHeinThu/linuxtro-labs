# Post-Mortem — `12-stage1-capstone-outage` (Stage 1 Boss Fight)

## Root Cause Chain (5 Compounding Layers)

This outage simulated a realistic multi-team post-reboot failure where every layer masked the layers above it until diagnosed bottom-up:

1. **Layer 1 · Storage / LVM (`vg_ltcap_inc` inactive & unmounted)**
   - The LVM volume group `vg_ltcap_inc` was left deactivated (`-wi-------`) and unmounted from `/srv/lt_cap_inc/data`, hiding `release-catalog.json` from the application. Activating the VG (`vgchange -ay`) and mounting the LV restored intact application data without touching host storage.
2. **Layer 2 · Systemd Backend (`lt-cap-inc-api.service`)**
   - Two unit/permission bugs prevented the backend from launching: a typo in `ExecStart` (`cap-inc-apii.py`) and mode `0700 root:root` on `cap-inc-api.py` which blocked the unprivileged `lt_cap_inc_svc` user from reading the script.
3. **Layer 3 · Nginx Reverse Proxy + SELinux (`Enforcing`)**
   - Three separate SELinux/Nginx faults stacked together: TCP port `8089` lacked `http_port_t` (blocking bind), `proxy_pass` targeted the wrong upstream port `18099` instead of `18081`, `httpd_can_network_connect` was `off` (causing `502 Bad Gateway` under SELinux), and `/srv/lt_cap_inc/www/index.html` had `admin_home_t` instead of `httpd_sys_content_t` (causing `403 Forbidden`).
4. **Layer 4 · Firewalld Least-Privilege Drift**
   - Port `8089/tcp` was closed while internal backend port `18081/tcp` had been opened during a hasty debug attempt — violating both availability and least privilege.
5. **Layer 5 · False-Green Healthcheck Script (`/srv/lt_cap_inc/bin/inc-healthcheck.sh`)**
   - Mode `0777` created a local privilege-escalation risk, missing `set -euo pipefail` + `|| true` made monitoring report `OK (exit 0)` during a total outage, and missing `trap ... EXIT` leaked `/var/tmp/lt_cap_inc_tmp.*` staging directories on disk.

## Production Prevention Checklist (Stage 1 Mastery Summary)

- **Always debug bottom-up:** Storage/Mount → Service/Process → Proxy/SELinux → Firewall → Monitoring. Fixing top layers first wastes time when lower layers are down.
- **Keep SELinux `Enforcing` and `firewalld` active:** Use `semanage port`, `semanage fcontext` + `restorecon`, and targeted `setsebool -P` — never disable host security controls to silence an error.
- **Verify real end-to-end traffic AND negative security cases:** Test `curl` against both static and proxied endpoints, confirm internal ports stay closed in `firewalld`, and verify monitoring scripts actually exit non-zero when an endpoint is down.
- **Automate the baseline (Stage 2 preview):** Every manual step you repaired across Missions `01`–`12` is what Stage 2 (Ansible, Podman, CI/CD, Prometheus) codifies so a bare-metal server can be rebuilt cleanly in minutes.
