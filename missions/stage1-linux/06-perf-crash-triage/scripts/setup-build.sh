#!/usr/bin/env bash
# Stage 2 setup for 06-perf-crash-triage.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "${SCRIPT_DIR}/clean.sh" >/dev/null 2>&1 || true

install -d -m 0755 /opt/lt-worker /etc/lt-worker /var/tmp/lt_worker

cat <<'PYEOF' > /opt/lt-worker/worker.py
#!/usr/bin/env python3
import http.server
import json
import os
import signal
import sys
import time


CONF_PATH = "/etc/lt-worker/worker.conf"
HB_PATH = "/var/tmp/lt_worker/heartbeat"


def load_mode():
    with open(CONF_PATH, encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if line.startswith("WORKER_MODE="):
                return line.split("=", 1)[1].strip()
    return "unknown"


class ReuseHTTPServer(http.server.HTTPServer):
    allow_reuse_address = True


class WorkerHandler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/metrics":
            mode = load_mode()
            with open(HB_PATH, "w", encoding="utf-8") as hb:
                hb.write(f"{int(time.time())} {mode}\n")
            payload = {"status": "ok", "service": "lt-worker", "mode": mode}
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
        sys.stdout.write(f"[lt-worker] {self.address_string()} - {fmt % args}\n")
        sys.stdout.flush()


def main():
    mode = load_mode()
    with open(HB_PATH, "w", encoding="utf-8") as hb:
        hb.write(f"{int(time.time())} {mode}\n")
    server = ReuseHTTPServer(("127.0.0.1", 8086), WorkerHandler)

    def handle_sigterm(_signum, _frame):
        sys.exit(0)

    signal.signal(signal.SIGTERM, handle_sigterm)
    print(f"[lt-worker] started mode={mode} on 127.0.0.1:8086", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
PYEOF

chmod 0755 /opt/lt-worker/worker.py
