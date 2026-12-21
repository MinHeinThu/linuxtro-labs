# Storage, Mount & LVM Triage Playbook

1. **Read mount failure logs:** `systemctl status <unit>.mount` and `sudo journalctl -u <unit>.mount -n 20`
2. **Compare real devices & UUIDs:** `lsblk -f` and `sudo blkid`
3. **Check disk & inode exhaustion:** `df -hT` and `df -i`
4. **Inspect LVM free capacity:** `sudo pvs && sudo vgs && sudo lvs`
5. **Grow safely without losing data:** `sudo lvextend -r -L +<size> /dev/<vg>/<lv>` (never run `mkfs` on live volumes!)
6. **Validate mount table before reboot:** `findmnt --verify` (or `--tab-file <file>`)
