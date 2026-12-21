# SELinux, OOM & Performance Triage Playbook

1. **Confirm SELinux stays Enforcing:** `getenforce` (never `setenforce 0`!)
2. **Read recent SELinux denials:** `sudo ausearch -m avc -ts recent`
3. **Fix SELinux custom ports & file contexts persistently:**
   - `sudo semanage port -l | grep http_port_t` -> `semanage port -a -t http_port_t -p tcp <port>`
   - `ls -laZ <path>` -> `semanage fcontext -a -t httpd_sys_content_t '<path>(/.*)?'` + `restorecon -Rv <path>`
4. **Diagnose cgroup OOM kills & limits:** `systemctl status <unit>` + `systemctl show <unit> -p MemoryMax -p CPUQuotaPerSecUSec -p TasksMax`
5. **Check live load & syscalls:** `vmstat 1 3`, `systemd-cgtop -n 1 --batch`, `strace -e trace=openat <cmd>`
