#!/usr/bin/env bash
# Clean teardown for 03-networking-firewall — removes ONLY lt-netapp & api.lt-lab.local artifacts.
set -euo pipefail

systemctl stop lt-netapp.service >/dev/null 2>&1 || true
systemctl disable lt-netapp.service >/dev/null 2>&1 || true
rm -f /etc/systemd/system/lt-netapp.service
systemctl daemon-reload >/dev/null 2>&1 || true
systemctl reset-failed lt-netapp.service >/dev/null 2>&1 || true

rm -rf /opt/lt-netapp /etc/lt-netapp
sed -i '/[[:space:]]api\.lt-lab\.local$/d' /etc/hosts 2>/dev/null || true

firewall-cmd --permanent --remove-port=8082/tcp >/dev/null 2>&1 || true
firewall-cmd --reload >/dev/null 2>&1 || true
