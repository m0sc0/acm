"""Small, dependency-free demo server; compatible with OpenShift arbitrary UIDs."""
import json
import os
import socket
import time
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

STARTED = time.monotonic()
ROOT = Path(__file__).resolve().parent / "web"


class Handler(SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Content-Security-Policy", "default-src 'self'; style-src 'self'; script-src 'self'; img-src 'self' data:; connect-src 'self'; object-src 'none'; frame-ancestors 'none'")
        super().end_headers()

    def do_GET(self):
        path = urlsplit(self.path).path
        if path in ("/healthz", "/readyz", "/api/status"):
            payload = {"status": "ok"}
            if path == "/api/status":
                payload.update(
                    pod=os.environ.get("POD_NAME", socket.gethostname()),
                    version=os.environ.get("APP_VERSION", "v1"),
                    uptime_seconds=round(time.monotonic() - STARTED),
                    environment="openshift" if os.environ.get("POD_NAME") else "local",
                )
            body = json.dumps(payload).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        # Never expose directory listings or server source.
        if path not in ("/", "/index.html", "/style.css", "/game.js", "/app.js", "/favicon.svg", "/assets/tgs-logo.png"):
            self.send_error(404)
            return
        return super().do_GET()

    def log_message(self, fmt, *args):
        # Probes are intentionally quiet; keep application requests visible in oc logs.
        if urlsplit(self.path).path not in ("/healthz", "/readyz"):
            super().log_message(fmt, *args)


if __name__ == "__main__":
    port = int(os.environ.get("PORT", "8080"))
    server = ThreadingHTTPServer(("0.0.0.0", port), partial(Handler, directory=str(ROOT)))
    print(f"TGS demo listening on http://0.0.0.0:{port}", flush=True)
    server.serve_forever()
