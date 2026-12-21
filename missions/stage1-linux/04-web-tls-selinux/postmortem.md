# Post-Mortem — `04-web-tls-selinux`

## Root Cause Summary (Stage 4 Cold Incident)
1. **SELinux Port Denial:** Port `8445/tcp` was not labeled `http_port_t`, causing Nginx (`httpd_t`) to fail at bind time with `13: Permission denied` even as root.
2. **SELinux File Context Mismatch:** `/srv/lt_web/index.html` carried an incompatible label (`user_tmp_t` — typical when files are created in `/tmp` and moved with `mv` instead of `cp`), causing Nginx to serve `403 Forbidden`.
3. **Overly Permissive TLS Key:** `/etc/pki/lt-web/server.key` was world-readable (`0644`), exposing the private TLS key to any local user.

## Repeatable Triage Playbook (Nginx + SELinux)
1. `getenforce` — confirm SELinux is Enforcing.
2. `sudo nginx -t` + `sudo journalctl -u nginx -n 25` — catch config syntax vs bind/permission failures.
3. `sudo ausearch -m avc -ts recent` (or `/var/log/audit/audit.log`) — read exact SELinux denial (`scontext`, `tcontext`, `tclass`).
4. `sudo semanage port -l | grep http_port_t` — verify custom ports are labeled.
5. `ls -laZ <webroot>` — verify `httpd_sys_content_t` and persist with `semanage fcontext` + `restorecon -Rv`.

## Production Prevention
- Always use `semanage fcontext` + `restorecon` instead of temporary `chcon` (which breaks on relabel).
- Copy (`cp`) instead of moving (`mv`) files out of `/tmp` so destination SELinux defaults apply.
- Never run `setenforce 0` in production — fix the exact port/context/boolean rule.
