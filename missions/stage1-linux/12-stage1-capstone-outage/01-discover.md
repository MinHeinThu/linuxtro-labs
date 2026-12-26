# Stage 1 · Discover — Bottom-Up Multi-Layer Outage Triage

Real production outages rarely break in just one layer. When an application portal stops responding, guessing randomly wastes hours. Senior Linux engineers diagnose **bottom-up**, proving each layer works before moving to the next:

## The 5-Layer Bottom-Up Triage Stack

1. **Layer 1 · Storage & LVM (`losetup`, `lvs`, `vgchange`, `mountpoint`)**
   - Verify the logical volume is active (`LV Attr` has `a` for active) and mounted at the expected path, and confirm critical data files are intact.
2. **Layer 2 · Backend Service (`systemctl`, `journalctl`, `ss -tlnp`)**
   - Confirm the systemd unit is `active (running)`, inspect unit `ExecStart` and script permissions for its unprivileged service user, and test the backend directly on loopback (`curl -fsS http://127.0.0.1:<backend_port>/api/catalog`).
3. **Layer 3 · Reverse Proxy & SELinux (`nginx -t`, `semanage`, `getsebool`, `ls -Z`)**
   - Under `SELinux Enforcing`, an Nginx reverse proxy on a custom port needs **three** things:
     - Port labeled `http_port_t` (`semanage port -a -t http_port_t -p tcp <port>`)
     - Static web root labeled `httpd_sys_content_t` (`semanage fcontext` + `restorecon`)
     - Upstream proxy boolean enabled (`setsebool -P httpd_can_network_connect on`)
   - Verify end-to-end through Nginx (`curl -fsS http://127.0.0.1:<proxy_port>/` and `/api/catalog`).
4. **Layer 4 · Host Firewall (`firewall-cmd --list-all` & `--permanent`)**
   - Only the **public proxy port** should be open permanently + at runtime. Internal loopback backend ports must stay closed in `firewalld`.
5. **Layer 5 · Ops Automation Script (`bash -n`, `bash -x`, `set -euo pipefail`, `trap`)**
   - Monitoring/healthcheck scripts must be `0755` (never world-writable), use `set -euo pipefail`, clean temp dirs with `trap ... EXIT`, and exit **non-zero** whenever a check fails (never swallow errors with `|| true`).

## Quick Atomic Inspections (Run on Your VM)

### 1. Check active LVM volumes and mounts
```bash
sudo lvs -o vg_name,lv_name,lv_attr,lv_size && mount | grep '/srv/lt_'
```
- **What to read:** The 5th character of `Attr` is `a` when an LV is active (`-wi-a-----`).

### 2. Check listening TCP sockets and owning processes
```bash
sudo ss -tlnp | grep -E ':(8088|8089|18080|18081) '
```
- **What to read:** Confirm both the internal backend (`127.0.0.1:1808x`) and Nginx (`808x`) are bound as expected.

### 3. Check SELinux mode, `http_port_t`, and Nginx proxy boolean
```bash
getenforce && sudo getsebool httpd_can_network_connect && sudo semanage port -l | grep '^http_port_t'
```
- **What to read:** `Enforcing`, `--> on`, and your custom Nginx port listed under `http_port_t`.

### 4. Check live vs. permanent firewalld rules
```bash
sudo firewall-cmd --list-ports && sudo firewall-cmd --permanent --list-ports
```
- **What to read:** Both runtime and permanent lists should expose only the intended proxy port.
