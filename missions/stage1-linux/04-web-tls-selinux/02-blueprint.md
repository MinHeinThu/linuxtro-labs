# Stage 2 · Build From Blueprint — Hardened Nginx HTTPS on Port 8445

## Scenario
Your team needs an internal HTTPS portal served by **Nginx** on custom port `8445` from custom webroot `/srv/lt_web/index.html` while **SELinux stays Enforcing**.
A static page has been staged at `/srv/lt_web/index.html` containing `LINUXTRO_WEB_OK`.

## Acceptance Criteria (Build Spec)

1. **SELinux Enforcing:**
   - `getenforce` MUST remain `Enforcing` (disabling SELinux fails grading).
2. **TLS Certificate (`/etc/pki/lt-web/`):**
   - Generate a self-signed TLS certificate at `/etc/pki/lt-web/server.crt` and private key at `/etc/pki/lt-web/server.key` (`chmod 0600` on the key).
3. **Nginx Server Block (`/etc/nginx/conf.d/lt-web.conf`):**
   - Listen on `127.0.0.1:8445 ssl` (or `8445 ssl`), serving root `/srv/lt_web` with `server.crt` and `server.key`.
   - `sudo nginx -t` passes cleanly, and `nginx.service` is `active` and `enabled`.
4. **SELinux Policy (Port + Persistent File Context):**
   - Label TCP port `8445` as `http_port_t` using `semanage port`.
   - Set persistent file context `httpd_sys_content_t` on `/srv/lt_web(/.*)?` using `semanage fcontext` and apply with `restorecon -Rv /srv/lt_web`.
5. **Live HTTPS Verification:**
   - `curl -skf https://127.0.0.1:8445/` returns HTTP `200` containing `LINUXTRO_WEB_OK`.

## Tool Palette
- TLS: `openssl req -x509 -nodes -newkey rsa:2048 -keyout ... -out ... -days 30 -subj "/CN=lt-web.local"`
- SELinux: `getenforce`, `ls -Z`, `semanage port -a -t http_port_t -p tcp ...`, `semanage fcontext -a -t httpd_sys_content_t ...`, `restorecon -Rv`, `ausearch -m avc -ts recent`
- Nginx: `nginx -t`, `systemctl enable --now nginx`, `journalctl -u nginx -n 20`, `curl -skfv https://127.0.0.1:8445/`
