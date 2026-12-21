# Networking & Firewalld Triage Playbook

1. **Verify host IPv4 address & route:** `ip -4 -br addr` and `ip route`
2. **Verify actual name resolution:** `getent hosts <hostname>` (checks `/etc/hosts` + DNS)
3. **Verify socket bind address (loopback vs all):** `sudo ss -tlnp` (`127.0.0.1` vs `0.0.0.0`)
4. **Isolate local vs LAN reachability:** `curl -v http://127.0.0.1:<port>` vs `curl -v http://<vm-ip>:<port>`
5. **Check active AND permanent firewalld rules:** `sudo firewall-cmd --list-all` and `sudo firewall-cmd --permanent --list-ports`
6. **Never stop `firewalld`:** open only the exact port (`--permanent --add-port=... && --reload`)
