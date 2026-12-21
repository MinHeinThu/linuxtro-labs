# Stage 4 · On-Call Incident Ticket — HTTPS Portal Down / 403 on Port 8445

> Severity: P1 · Nginx HTTPS Portal Outage
> Host: This Rocky Linux VM | Scope: `nginx.service`, `/etc/nginx/conf.d/lt-web.conf`, `/srv/lt_web`, SELinux policy

## Symptom
After migrating the internal HTTPS portal to custom port `8445` and webroot `/srv/lt_web`, `nginx.service` fails to start or returns `403 Forbidden` on `https://127.0.0.1:8445/`.

## Acceptance Criteria (Required to Close Ticket)
1. SELinux remains **Enforcing** (`getenforce` == `Enforcing`).
2. `sudo nginx -t` passes cleanly, and `nginx.service` is `active` and `enabled`.
3. SELinux policy allows `http_port_t` on TCP port `8445` AND `/srv/lt_web/index.html` carries `httpd_sys_content_t` (persisted via `semanage fcontext`).
4. Private key `/etc/pki/lt-web/server.key` has hardened permissions (not group/world readable, e.g. `0600`).
5. `curl -skf https://127.0.0.1:8445/` returns HTTP `200` containing `LINUXTRO_WEB_OK`.

## Rules
- Never run `setenforce 0`! Fix the underlying Nginx config, permissions, and SELinux labels.
- When repaired, run: `sudo lt-lab check 04-web-tls-selinux`
