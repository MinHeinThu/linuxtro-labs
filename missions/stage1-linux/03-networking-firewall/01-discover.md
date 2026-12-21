# Stage 1 · Discover — Network Interfaces, Sockets & Firewalld

> Time: 10 minutes | Goal: Learn the 4 core networking checks that explain 90% of "connection refused" and "timeout" outages.

## Mental Model

When a client connects to `http://api.lt-lab.local:8082/health`, 4 layers must ALL agree:
1. **Name Resolution (`/etc/hosts` or DNS):** Translates `api.lt-lab.local` into the server's real IPv4 address.
2. **Routing & Interface (`ip addr`, `ip route`):** Confirms which IP lives on this host.
3. **Socket Binding (`ss -tlnp`):** A service bound to `127.0.0.1:8082` ONLY accepts loopback traffic — external connections to the VM's LAN IP fail with `Connection refused`! It must bind `0.0.0.0:8082` (or the specific NIC IP).
4. **Host Firewall (`firewalld`):** Even if the app binds `0.0.0.0:8082`, Rocky Linux's `firewalld` drops packets unless `8082/tcp` is allowed (both runtime AND `--permanent` so it survives reboot). **Never disable `firewalld` as a "fix".**

## Atomic Inspection Commands (Run One by One on Your VM)

1. **List network interfaces and IPv4 addresses:**
   ```bash
   ip -4 -br addr
   ```
   - **What to read:** Interface name (`enp...` or `eth0`), `UP` state, and the primary non-loopback IPv4 address.

2. **Test name resolution the way Linux applications actually resolve names:**
   ```bash
   getent hosts localhost
   ```
   - **What to read:** Shows the resolved IP using `/etc/nsswitch.conf` order (`files` `/etc/hosts` before `dns`).

3. **Check listening TCP sockets and bind addresses:**
   ```bash
   sudo ss -tlnp
   ```
   - **What to read:** Look carefully at `127.0.0.1:<port>` (loopback only!) vs `0.0.0.0:<port>` or `*:<port>` (all interfaces).

4. **Inspect active firewalld rules:**
   ```bash
   sudo firewall-cmd --list-all
   ```
   - **What to read:** Active zone, `services:` (ensure `ssh` stays allowed!), and `ports:`.

When ready, start Stage 2 (Build):
  sudo lt-lab start 03-networking-firewall
