#!/usr/bin/env bash
# Stage 3: Silently break socket binding (loopback-only) and remove firewalld rule.
set -euo pipefail

if [[ -f /etc/lt-netapp/netapp.env ]]; then
  if grep -q '^BIND_HOST=' /etc/lt-netapp/netapp.env; then
    sed -i 's/^BIND_HOST=.*/BIND_HOST=127.0.0.1/' /etc/lt-netapp/netapp.env
  else
    printf 'BIND_HOST=127.0.0.1\n' >> /etc/lt-netapp/netapp.env
  fi
fi

systemctl restart lt-netapp.service >/dev/null 2>&1 || true
firewall-cmd --permanent --remove-port=8082/tcp >/dev/null 2>&1 || true
firewall-cmd --reload >/dev/null 2>&1 || true
