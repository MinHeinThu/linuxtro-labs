# Stage 1 · Discover — Nginx Config, TLS & SELinux Contexts

> Time: 10 minutes | Goal: Learn how to inspect Nginx configs and diagnose SELinux denials without ever disabling SELinux.

## Mental Model

On Rocky Linux / RHEL with **SELinux Enforcing**, running Nginx (`httpd_t`) on a non-standard port or custom directory triggers two classic mandatory access controls:
1. **SELinux Port Labeling (`http_port_t`):** Nginx is only allowed to bind ports labeled `http_port_t` (80, 443, 8080, 8443, etc.). Binding a custom port like `8445` fails with `bind() to 0.0.0.0:8445 failed (13: Permission denied)` until you add `8445/tcp` to `http_port_t` via `semanage port`.
2. **SELinux File Context (`httpd_sys_content_t`):** Nginx can read `/usr/share/nginx/html`, but a custom folder like `/srv/lt_web` or a file moved from `/tmp` (`user_tmp_t`) produces **HTTP 403 Forbidden** until labeled `httpd_sys_content_t` via `semanage fcontext` + `restorecon`.
3. **Never cheat with `setenforce 0`!** Fix the SELinux policy so security stays `Enforcing`.

## Atomic Inspection Commands (Run One by One on Your VM)

1. **Verify SELinux mode:**
   ```bash
   getenforce
   ```
   - **What to read:** Must show `Enforcing`.

2. **Check file SELinux labels (`-Z`):**
   ```bash
   ls -laZ /usr/share/nginx/html
   ```
   - **What to read:** Notice the type field (`httpd_sys_content_t`) that allows Nginx to serve files.

3. **List TCP ports SELinux allows Nginx (`http_port_t`) to bind:**
   ```bash
   sudo semanage port -l | grep '^http_port_t'
   ```
   - **What to read:** Allowed port list; any port NOT listed here will be blocked by SELinux.

4. **Test Nginx config syntax before reloading:**
   ```bash
   sudo nginx -t
   ```
   - **What to read:** Confirms config syntax is OK before restarting Nginx.

When ready, start Stage 2 (Build):
  sudo lt-lab start 04-web-tls-selinux
