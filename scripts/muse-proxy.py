#!/usr/bin/env python3
"""Password proxy in front of Muse (stdlib only). Only passes on POST requests to the paths in ROUTES.

Listens on 127.0.0.1:18081 and talks to 127.0.0.1:18080. Without the right password: 401.
The password comes from the file in MUSE_KEY_FILE and never goes to the log. Installed by scripts/install-proxy.sh.
"""
import hashlib
import hmac
import http.client
import json
import os
import select
import socket
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LISTEN = ("127.0.0.1", int(os.environ.get("MUSE_PROXY_PORT", "18081")))
UPSTREAM = ("127.0.0.1", int(os.environ.get("MUSE_PORT", "18080")))
TIMEOUT = float(os.environ.get("MUSE_PROXY_TIMEOUT", "300"))
MAX_BODY = 16 * 1024 * 1024
ROUTES = ("/v1/chat/completions", "/v1/messages", "/v1/messages/count_tokens")  # OpenAI, Anthropic (Claude Code)

with open(os.environ["MUSE_KEY_FILE"], encoding="ascii") as f:
    KEY = f.read().strip()
if len(KEY) < 32:
    raise SystemExit("password missing or shorter than 32 characters")
KEY_HASH = hashlib.sha256(KEY.encode()).digest()
del KEY


class ClientGone(Exception):
    pass


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server_version = "proxy"
    sys_version = ""
    timeout = 30  # longest wait for the client to send headers and body

    def reply(self, status, message, extra=()):
        body = json.dumps({"error": {"message": message, "code": status}}).encode()
        self.close_connection = True  # the request body may not have been read
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Connection", "close")
        for name, value in extra:
            self.send_header(name, value)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def authorized(self):
        scheme, _, token = self.headers.get("Authorization", "").partition(" ")
        given = hashlib.sha256(token.strip().encode("utf-8", "surrogateescape")).digest()
        return hmac.compare_digest(given, KEY_HASH) and scheme.lower() == "bearer"

    def handle_any(self):
        # The password comes first: without it, nobody can even tell which paths exist.
        if not self.authorized():
            return self.reply(401, "unauthorized", [("WWW-Authenticate", "Bearer")])
        route = self.path.partition("?")[0]
        if route not in ROUTES:
            return self.reply(404, "not found")
        if self.command != "POST":
            return self.reply(405, "method not allowed", [("Allow", "POST")])
        if self.headers.get("Transfer-Encoding") or not self.headers.get("Content-Length", "").isdigit():
            return self.reply(411, "Content-Length required")
        length = int(self.headers["Content-Length"])
        if length > MAX_BODY:
            return self.reply(413, "request too large")
        body = self.rfile.read(length)
        if len(body) != length:
            self.close_connection = True
            return None
        return self.forward(route, body)

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = do_HEAD = do_OPTIONS = handle_any

    def wait_upstream(self, sock):
        """Wait for Muse to answer. If the client gives up first, free the model."""
        deadline = time.monotonic() + TIMEOUT
        watch = [sock, self.connection]
        while True:
            left = deadline - time.monotonic()
            if left <= 0:
                raise socket.timeout
            ready = select.select(watch, [], [], left)[0]
            if sock in ready:
                return
            if self.connection in ready:
                if not self.connection.recv(1, socket.MSG_PEEK):
                    raise ClientGone
                watch = [sock]  # data of the next request arrived: leave it for later

    def forward(self, route, body):
        self.connection.settimeout(TIMEOUT)
        up = http.client.HTTPConnection(*UPSTREAM, timeout=TIMEOUT)
        started = False
        try:
            up.request("POST", route, body, {
                "Content-Type": self.headers.get("Content-Type", "application/json"),
                "Accept": self.headers.get("Accept", "*/*"),
            })
            self.wait_upstream(up.sock)
            res = up.getresponse()
            size = res.getheader("Content-Length")
            started = True
            self.send_response(res.status)
            self.send_header("Content-Type", res.getheader("Content-Type", "application/json"))
            self.send_header("Cache-Control", "no-store")
            if size is not None:
                self.send_header("Content-Length", size)
            else:
                self.send_header("Transfer-Encoding", "chunked")
            self.end_headers()
            while chunk := res.read1(65536):
                self.wfile.write(chunk if size is not None else b"%x\r\n%s\r\n" % (len(chunk), chunk))
                self.wfile.flush()
            if size is None:
                self.wfile.write(b"0\r\n\r\n")
        except (ClientGone, BrokenPipeError, ConnectionResetError) as err:
            self.close_connection = True
            if not started and not isinstance(err, ClientGone):
                self.reply(502, "model connection lost")
        except socket.timeout:
            self.close_connection = True
            if not started:
                self.reply(504, "model timeout")
        except (OSError, http.client.HTTPException):
            self.close_connection = True
            if not started:
                self.reply(502, "model offline")
        finally:
            self.connection.settimeout(self.timeout)
            up.close()

    def log_message(self, fmt, *args):
        print(fmt % args, flush=True)


class Server(ThreadingHTTPServer):
    daemon_threads = True
    request_queue_size = 64

    def handle_error(self, request, client_address):
        pass  # connections cut midway


if __name__ == "__main__":
    print(f"proxy on {LISTEN[0]}:{LISTEN[1]} -> {UPSTREAM[0]}:{UPSTREAM[1]}", flush=True)
    Server(LISTEN, Handler).serve_forever()
