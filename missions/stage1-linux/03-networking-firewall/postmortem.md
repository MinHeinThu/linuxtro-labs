# Post-Mortem — `03-networking-firewall`

## Root Cause Summary (Stage 4 Cold Incident)
Three real-world networking bugs stacked together:
1. **Stale Host Mapping:** `/etc/hosts` pointed `api.lt-lab.local` to an unreachable documentation IP (`198.51.100.99`) instead of the VM's primary IPv4 address.
2. **Loopback-Only Bind:** `BIND_HOST=127.0.0.1` caused the app to listen only on loopback (`127.0.0.1:8082`), refusing connections arriving on the VM's LAN IP.
3. **Firewall Block:** `firewalld` did not allow `8082/tcp` in runtime or permanent rules.

## Repeatable Triage Playbook (Network Unreachable)
1. `getent hosts <hostname>` — verify name resolution matches `ip -4 -br addr`.
2. `sudo ss -tlnp` — confirm the service listens on the right port AND bind address (`0.0.0.0` vs `127.0.0.1`).
3. `curl -v http://127.0.0.1:<port>` vs `curl -v http://<vm-ip>:<port>` — isolate app vs network/firewall.
4. `sudo firewall-cmd --list-all` and `--permanent --list-ports` — verify rules are both active AND persistent.

## Production Prevention
- Never "fix" connectivity by running `systemctl stop firewalld` — open only the exact required port/zone.
- Always pair `--permanent` with `--reload` in `firewall-cmd` so runtime and reboot state match.
