#!/usr/bin/env bash
# Stage 2 setup: clean previous state and stage only /opt/lt-pulse/server.py + /etc/lt-pulse/ dir.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "${SCRIPT_DIR}/clean.sh" >/dev/null 2>&1 || true

install -d -m 0755 /opt/lt-pulse /etc/lt-pulse

cat <<'PYEOF' > /opt/lt-pulse/server.py
#!/usr/bin/env python3
import http.server
import json
import os
import signal
import sys


class ReuseHTTPServer(http.server.HTTPServer):
    allow_reuse_address = True


class PulseHandler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/health":
            payload = {
                "status": "ok",
                "service": "lt-pulse",
                "env": os.environ.get("APP_ENV", "unset"),
                "port": int(os.environ.get("PORT", "8081")),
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
        sys.stdout.write(f"[lt-pulse] {self.address_string()} - {fmt % args}\n")
        sys.stdout.flush()


def main():
    port = int(os.environ.get("PORT", "8081"))
    server = ReuseHTTPServer(("127.0.0.1", port), PulseHandler)

    def handle_sigterm(_signum, _frame):
        sys.exit(0)

    signal.signal(signal.SIGTERM, handle_sigterm)
    print(f"[lt-pulse] listening on 127.0.0.1:{port} (env={os.environ.get('APP_ENV', 'unset')})", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
PYEOF

chown root:root /opt/lt-pulse/server.py
chmod 0755 /opt/lt-pulse/server.py
