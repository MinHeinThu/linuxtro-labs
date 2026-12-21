# Service Down Triage Playbook

1. **Check unit status & PID:** `systemctl status <unit> --no-pager`
2. **Read exact crash error:** `sudo journalctl -u <unit> -n 30 --no-pager`
3. **Inspect full effective unit + drop-ins:** `systemctl cat <unit> --no-pager`
4. **Verify file & user permissions:** `ls -la <exec-path> <env-file>` and `id <service-user>`
5. **Confirm listening socket & live response:** `sudo ss -tlnp` and `curl -iv http://127.0.0.1:<port>/health`
6. **After editing any unit:** always run `sudo systemctl daemon-reload && sudo systemctl restart <unit>`
