#!/usr/bin/env bash
# Stage 2 setup for 03-networking-firewall.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "${SCRIPT_DIR}/clean.sh" >/dev/null 2>&1 || true

install -d -m 0755 /opt/lt-netapp /etc/lt-netapp

cat <<'PYEOF' > /opt/lt-netapp/server.py
#!/usr/bin/env python3
import http.server
import json
import os
import signal
import sys


class ReuseHTTPServer(http.server.HTTPServer):
    allow_reuse_address = True


class NetAppHandler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/health":
            payload = {
                "status": "ok",
                "service": "lt-netapp",
                "bind": os.environ.get("BIND_HOST", "127.0.0.1"),
                "port": int(os.environ.get("PORT", "8082")),
            }
            body = (json.dumps(payload) + "\n").encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        else:
            self.send_response(404)
            self.end_headers()

    def log_message(self, fmt, *args):
        sys.stdout.write(f"[lt-netapp] {self.address_string()} - {fmt % args}\n")
        sys.stdout.flush()


def main():
    bind_host = os.environ.get("BIND_HOST", "127.0.0.1")
    port = int(os.environ.get("PORT", "8082"))
    server = ReuseHTTPServer((bind_host, port), NetAppHandler)

    def handle_sigterm(_signum, _frame):
        sys.exit(0)

    signal.signal(signal.SIGTERM, handle_sigterm)
    print(f"[lt-netapp] listening on {bind_host}:{port}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
PYEOF

chmod 0755 /opt/lt-netapp/server.py
systemctl enable --now firewalld >/dev/null 2>&1 || true
