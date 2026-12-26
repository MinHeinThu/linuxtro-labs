#!/usr/bin/env bash
# setup-build.sh — Stage 2 isolated 5-layer capstone workspace setup for 12-stage1-capstone-outage.
# NEVER touches host disks (/dev/vda, /dev/sda), host /etc/fstab, or host SSH port 22.
set -euo pipefail

BASE_DIR="/srv/lt_cap"
DATA_MNT="${BASE_DIR}/data"
PV_IMG="/var/tmp/lt_cap_pv.img"
VG_NAME="vg_ltcap"
UNIT_FILE="/etc/systemd/system/lt-cap-api.service"
NGINX_CONF="/etc/nginx/conf.d/lt-cap.conf"

cleanup_lvm_loop() {
  local mnt="$1" vg="$2" img="$3"
  if mountpoint -q "${mnt}" 2>/dev/null; then
    umount "${mnt}" 2>/dev/null || umount -l "${mnt}" 2>/dev/null || true
  fi
  if vgs "${vg}" >/dev/null 2>&1; then
    vgchange -an "${vg}" >/dev/null 2>&1 || true
    vgremove -f "${vg}" >/dev/null 2>&1 || true
  fi
  if [[ -f "${img}" ]]; then
    local dev
    while IFS= read -r dev; do
      [[ -n "${dev}" ]] || continue
      pvremove -ff -y "${dev}" >/dev/null 2>&1 || true
      if command -v lvmdevices >/dev/null 2>&1; then
        lvmdevices --deldev "${dev}" >/dev/null 2>&1 || true
      fi
      losetup -d "${dev}" 2>/dev/null || true
    done < <(losetup -j "${img}" -O NAME --noheadings 2>/dev/null || true)
  fi
}

# Clean previous Stage 2 state cleanly (mission-scoped only).
systemctl disable --now lt-cap-api.service >/dev/null 2>&1 || true
rm -f -- "${UNIT_FILE}" "${NGINX_CONF}"
systemctl daemon-reload
systemctl reset-failed lt-cap-api.service >/dev/null 2>&1 || true

cleanup_lvm_loop "${DATA_MNT}" "${VG_NAME}" "${PV_IMG}"
rm -f -- "${PV_IMG}"
rm -rf "${BASE_DIR}"
find /var/tmp -maxdepth 1 -name 'lt_cap_tmp.*' -exec rm -rf -- {} +

if command -v semanage >/dev/null 2>&1; then
  if semanage port -l -C 2>/dev/null | grep -Eq 'http_port_t.*(^|[^0-9])8088([^0-9]|$)'; then
    semanage port -d -t http_port_t -p tcp 8088 2>/dev/null || true
  fi
  if semanage fcontext -l -C 2>/dev/null | grep -Fq '/srv/lt_cap/www'; then
    semanage fcontext -d '/srv/lt_cap/www(/.*)?' 2>/dev/null || true
  fi
fi

if systemctl is-active --quiet firewalld 2>/dev/null; then
  firewall-cmd --permanent --remove-port=8088/tcp >/dev/null 2>&1 || true
  firewall-cmd --permanent --remove-port=18080/tcp >/dev/null 2>&1 || true
  firewall-cmd --reload >/dev/null 2>&1 || true
fi

if ! id lt_cap_svc >/dev/null 2>&1; then
  useradd -r -M -s /sbin/nologin lt_cap_svc
fi

mkdir -p "${BASE_DIR}/bin" "${BASE_DIR}/data" "${BASE_DIR}/www" "${BASE_DIR}/seed" "${BASE_DIR}/reports"

# Pre-create 128 MiB raw loopback disk image for LVM.
dd if=/dev/zero of="${PV_IMG}" bs=1M count=128 status=none

# Seed release catalog (learner copies this onto mounted LVM volume).
cat > "${BASE_DIR}/seed/release-catalog.json" <<'EOF'
{
  "service": "lt-cap-portal",
  "release": "2026.12.1",
  "capstone_integrity": "lt-cap-v1-verified",
  "tier": "production"
}
EOF

# Static portal landing page served by Nginx on port 8088.
cat > "${BASE_DIR}/www/index.html" <<'EOF'
<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><title>Linuxtro Capstone Portal</title></head>
<body><h1>Linuxtro Capstone Portal — OK</h1></body>
</html>
EOF

# Python 3 backend API reading /srv/lt_cap/data/release-catalog.json on 127.0.0.1:18080.
cat > "${BASE_DIR}/bin/cap-api.py" <<'EOF'
#!/usr/bin/env python3
import http.server
import json
import os
import socketserver

DATA_FILE = "/srv/lt_cap/data/release-catalog.json"


class ReusableTCPServer(socketserver.TCPServer):
    allow_reuse_address = True


class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def _send(self, code, payload):
        body = json.dumps(payload).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/health":
            self._send(200, {"status": "ok"})
            return
        if self.path == "/api/catalog":
            if not os.path.isfile(DATA_FILE):
                self._send(503, {"status": "error", "detail": "catalog storage unavailable"})
                return
            try:
                with open(DATA_FILE, "r", encoding="utf-8") as fh:
                    data = json.load(fh)
                data["status"] = "ok"
                self._send(200, data)
            except Exception as exc:
                self._send(500, {"status": "error", "detail": str(exc)})
            return
        self._send(404, {"status": "not_found"})


if __name__ == "__main__":
    with ReusableTCPServer(("127.0.0.1", 18080), Handler) as httpd:
        httpd.serve_forever()
EOF

chown -R root:root "${BASE_DIR}"
chmod 0755 "${BASE_DIR}" "${BASE_DIR}/bin" "${BASE_DIR}/data" "${BASE_DIR}/www" "${BASE_DIR}/seed" "${BASE_DIR}/reports" "${BASE_DIR}/bin/cap-api.py"
chmod 0644 "${BASE_DIR}/www/index.html" "${BASE_DIR}/seed/release-catalog.json"

printf 'Stage 2 Capstone workspace ready at %s (PV image: %s)\n' "${BASE_DIR}" "${PV_IMG}"
