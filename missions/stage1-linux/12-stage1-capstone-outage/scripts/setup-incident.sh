#!/usr/bin/env bash
# setup-incident.sh — Stage 4 Cold Incident (Stage 1 Boss Fight) for 12-stage1-capstone-outage.
# Plants 5 realistic compounding outages across LVM, Systemd, Nginx/SELinux, Firewalld, and Bash Ops.
set -euo pipefail

INC_DIR="/srv/lt_cap_inc"
DATA_MNT="${INC_DIR}/data"
PV_IMG="/var/tmp/lt_cap_inc_pv.img"
VG_NAME="vg_ltcap_inc"
LV_NAME="lv_ltcap_inc"
UNIT_FILE="/etc/systemd/system/lt-cap-inc-api.service"
NGINX_CONF="/etc/nginx/conf.d/lt-cap-inc.conf"
HC_SCRIPT="${INC_DIR}/bin/inc-healthcheck.sh"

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

# Clean previous Stage 4 incident state cleanly (and clear Stage 2 nginx conf so nginx starts cleanly once Stage 4 is fixed).
systemctl disable --now lt-cap-inc-api.service >/dev/null 2>&1 || true
rm -f -- "${UNIT_FILE}" "${NGINX_CONF}" /etc/nginx/conf.d/lt-cap.conf
systemctl daemon-reload
systemctl reset-failed lt-cap-inc-api.service >/dev/null 2>&1 || true

cleanup_lvm_loop "${DATA_MNT}" "${VG_NAME}" "${PV_IMG}"
rm -f -- "${PV_IMG}"
rm -rf "${INC_DIR}"
find /var/tmp -maxdepth 1 -name 'lt_cap_inc_tmp.*' -exec rm -rf -- {} +

if command -v semanage >/dev/null 2>&1; then
  if semanage port -l -C 2>/dev/null | grep -Eq 'http_port_t.*(^|[^0-9])8089([^0-9]|$)'; then
    semanage port -d -t http_port_t -p tcp 8089 2>/dev/null || true
  fi
  if semanage fcontext -l -C 2>/dev/null | grep -Fq '/srv/lt_cap_inc/www'; then
    semanage fcontext -d '/srv/lt_cap_inc/www(/.*)?' 2>/dev/null || true
  fi
fi

if ! id lt_cap_inc_svc >/dev/null 2>&1; then
  useradd -r -M -s /sbin/nologin lt_cap_inc_svc
fi

mkdir -p "${INC_DIR}/bin" "${INC_DIR}/data" "${INC_DIR}/www" "${INC_DIR}/reports"

# === LAYER 1 DEFECT: Create LVM volume with critical catalog, then unmount & deactivate VG! ===
dd if=/dev/zero of="${PV_IMG}" bs=1M count=128 status=none
LOOP_DEV="$(losetup -f --show "${PV_IMG}")"
pvcreate -q "${LOOP_DEV}"
vgcreate -q "${VG_NAME}" "${LOOP_DEV}"
lvcreate -q -L 96M -n "${LV_NAME}" "${VG_NAME}"
mkfs.ext4 -q "/dev/${VG_NAME}/${LV_NAME}"

mount "/dev/${VG_NAME}/${LV_NAME}" "${DATA_MNT}"
cat > "${DATA_MNT}/release-catalog.json" <<'EOF'
{
  "service": "lt-cap-inc-portal",
  "release": "2026.12.2-hotfix",
  "capstone_integrity": "lt-cap-inc-v2-verified",
  "tier": "production"
}
EOF
chmod 0644 "${DATA_MNT}/release-catalog.json"
umount "${DATA_MNT}"
vgchange -an "${VG_NAME}" >/dev/null

# === LAYER 2 DEFECT: Backend script mode 0700 (unreadable by lt_cap_inc_svc) + ExecStart typo! ===
cat > "${INC_DIR}/bin/cap-inc-api.py" <<'EOF'
#!/usr/bin/env python3
import http.server
import json
import os
import socketserver

DATA_FILE = "/srv/lt_cap_inc/data/release-catalog.json"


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
    with ReusableTCPServer(("127.0.0.1", 18081), Handler) as httpd:
        httpd.serve_forever()
EOF
chown root:root "${INC_DIR}/bin/cap-inc-api.py"
chmod 0700 "${INC_DIR}/bin/cap-inc-api.py"

cat > "${UNIT_FILE}" <<'EOF'
[Unit]
Description=Linuxtro Capstone Incident API Backend (Port 18081)
After=network.target

[Service]
Type=simple
User=lt_cap_inc_svc
ExecStart=/usr/bin/python3 /srv/lt_cap_inc/bin/cap-inc-apii.py
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable lt-cap-inc-api.service >/dev/null 2>&1 || true
systemctl start lt-cap-inc-api.service >/dev/null 2>&1 || true

# === LAYER 3 DEFECT: Nginx wrong upstream port (18099), missing http_port_t (8089), bad fcontext, boolean off! ===
cat > "${INC_DIR}/www/index.html" <<'EOF'
<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><title>Linuxtro Incident Portal</title></head>
<body><h1>Linuxtro Capstone Incident Portal — OK</h1></body>
</html>
EOF
chmod 0644 "${INC_DIR}/www/index.html"
chcon -t admin_home_t "${INC_DIR}/www/index.html" 2>/dev/null || true
setsebool -P httpd_can_network_connect off >/dev/null 2>&1 || true

cat > "${NGINX_CONF}" <<'EOF'
server {
    listen 8089;
    server_name _;

    location = / {
        root /srv/lt_cap_inc/www;
        try_files /index.html =404;
    }

    location /api/ {
        proxy_pass http://127.0.0.1:18099;
        proxy_set_header Host $host;
    }
}
EOF
systemctl restart nginx >/dev/null 2>&1 || true

# === LAYER 4 DEFECT: Port 8089 closed, internal backend 18081 mistakenly exposed in firewalld! ===
if systemctl is-active --quiet firewalld 2>/dev/null; then
  firewall-cmd --permanent --remove-port=8089/tcp >/dev/null 2>&1 || true
  firewall-cmd --permanent --add-port=18081/tcp >/dev/null 2>&1 || true
  firewall-cmd --reload >/dev/null 2>&1 || true
fi

# === LAYER 5 DEFECT: World-writable 0777 false-green healthcheck script + leaked temp dir! ===
cat > "${HC_SCRIPT}" <<'EOF'
#!/usr/bin/env bash
# Broken portal healthcheck script
URL=${1:-http://127.0.0.1:8089/api/catalog}
TMP_DIR=$(mktemp -d /var/tmp/lt_cap_inc_tmp.XXXXXX)
curl -s $URL | grep -q "lt-cap-inc-v2-verified" || true
echo "2026-12-26T00:00:00Z OK catalog_sha256=fakehash0000" > /srv/lt_cap_inc/reports/health-status.txt
exit 0
EOF
chmod 0777 "${HC_SCRIPT}"

mkdir -p /var/tmp/lt_cap_inc_tmp.leaked1
printf '2026-12-26T00:00:00Z OK catalog_sha256=stale0000\n' > "${INC_DIR}/reports/health-status.txt"

chmod 0755 "${INC_DIR}" "${INC_DIR}/bin" "${INC_DIR}/data" "${INC_DIR}/www" "${INC_DIR}/reports"
printf 'Stage 4 Capstone Boss Fight ready under %s (host SSH, /etc/fstab, and root disk untouched).\n' "${INC_DIR}"
