#!/usr/bin/env python3
"""The comparison's relay (step 10.3; docs/plans/step10.md S5, S6). One relay
serves one run: the run's client has it as ANTHROPIC_BASE_URL, and the
firewall lets the run reach nothing else.

    python3 relay.py --code CODE --log FILE --port-file FILE
                     [--upstream URL] [--key-file FILE]
                     [--max-requests N] [--max-seconds S]

It answers only POST /v1/messages and POST /v1/messages/count_tokens (with
at most a beta=true query) and refuses every other method, path and
absolute address, and a body that asks for a tool the API runs itself (a
tool with a type of its own, such as web search, web fetch or code
execution) or an MCP server, as those would reach other hosts. It forwards
an allow-list of headers whose values hold no CR, LF or NUL, drops Host,
Connection and Content-Length, and hands curl the headers through a pipe
(never its command line, never a file), with `--proto =https`; curl takes
the session's proxy from its environment, and leaves the proxy's own
answer out (`--suppress-connect-headers`). On the subscription route it passes the client's
Authorization through; with --key-file (the API-key route) it drops the
client's credentials and adds the key from that file. Each answer is
streamed to the client as it comes, one thread per connection.

Its log (JSON lines) holds, per request, the run's code, the path, the
request's size, its model and effort, whether it holds the method's start
line and the release it names, the kind of credential (bearer, key or none)
and the first 12 hex digits of its sha256, the status, and the tokens the
answer reports; for a refusal, only its reason and the method. Never a
header's value or any text; never the rate-limit headers' values.
"""

import argparse
import hashlib
import http.server
import json
import os
import re
import subprocess
import sys
import threading
import time

PATHS = {"/v1/messages", "/v1/messages/count_tokens"}
QUERIES = {"", "beta=true"}
HEADER_OK = re.compile(r"^(?:authorization|content-type|accept|user-agent|x-app|anthropic-[a-z0-9-]+|x-stainless-[a-z0-9-]+|x-claude-code-session-id)$")
PASS_BACK = re.compile(r"^(?:content-type|request-id|retry-after|x-should-retry|anthropic-ratelimit-unified-[a-z0-9-]+|anthropic-organization-id)$", re.IGNORECASE)
BAD_VALUE = re.compile(r"[\r\n\0]")
MAX_BODY = 32 * 1024 * 1024
START_LINE = b"METHOD-ACTIVE"
START_VERSION = re.compile(rb"METHOD-ACTIVE (v[0-9][0-9A-Za-z.+-]{0,30})")
SERVER_TOOL = "a server tool or MCP server"


class State:
    def __init__(self, args):
        self.args = args
        self.lock = threading.Lock()
        self.count = 0
        self.started = time.monotonic()
        self.key = None
        if args.key_file:
            with open(args.key_file) as f:
                self.key = f.read().strip()

    def log(self, entry):
        entry = dict(entry, code=self.args.code, t=round(time.monotonic() - self.started, 3))
        with self.lock:
            with open(self.args.log, "a") as f:
                f.write(json.dumps(entry, sort_keys=True) + "\n")

    def take_turn(self):
        """True while the run is within its caps."""
        with self.lock:
            self.count += 1
            if self.args.max_requests and self.count > self.args.max_requests:
                return False
            if self.args.max_seconds and time.monotonic() - self.started > self.args.max_seconds:
                return False
            return True


def body_facts(body):
    """The model, the effort and whether the method's start line is there,
    read from a request body; never any of its text."""
    m = START_VERSION.search(body)
    facts = {"model": None, "effort": None, "method_active": START_LINE in body,
             "method_version": m.group(1).decode() if m else None}
    try:
        data = json.loads(body)
    except ValueError:
        return facts
    if isinstance(data, dict):
        model = data.get("model")
        facts["model"] = model if isinstance(model, str) and re.match(r"^[A-Za-z0-9._:-]{1,80}$", model) else None
        for key in ("effort",):
            v = data.get(key)
            if isinstance(v, str) and re.match(r"^[a-z]{1,12}$", v):
                facts["effort"] = v
        oc = data.get("output_config")
        if isinstance(oc, dict) and isinstance(oc.get("effort"), str) and re.match(r"^[a-z]{1,12}$", oc["effort"]):
            facts["effort"] = oc["effort"]
    return facts


def asks_server_tool(body):
    """True when a request body asks for a tool the API runs itself (one
    with a type other than custom) or an MCP server."""
    try:
        data = json.loads(body)
    except ValueError:
        return False
    if not isinstance(data, dict):
        return False
    if data.get("mcp_servers"):
        return True
    tools = data.get("tools") if isinstance(data.get("tools"), list) else []
    return any(isinstance(t, dict) and t.get("type") not in (None, "custom") for t in tools)


def short_sha(value):
    return hashlib.sha256(value.encode()).hexdigest()[:12]


USAGE = re.compile(rb'"(input_tokens|output_tokens|cache_read_input_tokens|cache_creation_input_tokens)"\s*:\s*(\d+)')


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.0"
    server_version = "bench-relay"

    def log_message(self, fmt, *args):  # no stderr chatter
        pass

    def refuse(self, status, why):
        self.server.state.log({"refused": why, "method": self.command})
        self.send_response(status)
        self.send_header("content-type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps({"type": "error", "error": {"type": "relay", "message": why}}).encode())

    def do_GET(self):
        self.refuse(404, "not a forwarded path")

    do_PUT = do_DELETE = do_PATCH = do_HEAD = do_OPTIONS = do_GET

    def do_CONNECT(self):
        self.refuse(405, "CONNECT")

    def do_POST(self):
        state = self.server.state
        path, _, query = self.path.partition("?")
        if not path.startswith("/") or path not in PATHS or query not in QUERIES:
            return self.refuse(404, "not a forwarded path")
        try:
            length = int(self.headers.get("content-length", "0"))
        except ValueError:
            return self.refuse(400, "a content-length that is not a number")
        if length < 0 or length > MAX_BODY:
            return self.refuse(413, "a body over the limit")
        body = self.rfile.read(length)
        if asks_server_tool(body):
            return self.refuse(403, SERVER_TOOL)
        lines = []
        auth = "none"
        auth_sha = None
        for name, value in self.headers.items():
            low = name.lower()
            if not HEADER_OK.match(low):
                continue
            if BAD_VALUE.search(value):
                return self.refuse(400, "a header value with a line break")
            if low == "authorization":
                if state.key is not None:
                    continue
                auth = "bearer"
                auth_sha = short_sha(value[7:] if value.lower().startswith("bearer ") else value)
            lines.append("%s: %s" % (low, value))
        if "x-api-key" in (n.lower() for n in self.headers.keys()) and state.key is None:
            auth = "key" if auth == "none" else auth + "+key"
        if state.key is not None:
            lines.append("x-api-key: %s" % state.key)
            auth = "relay-key"
            auth_sha = short_sha(state.key)
        facts = body_facts(body)
        if not state.take_turn():
            state.log(dict(facts, path=path, size=len(body), auth=auth, auth_sha=auth_sha, status="over-cap"))
            self.send_response(529)
            self.send_header("content-type", "application/json")
            self.end_headers()
            self.wfile.write(b'{"type":"error","error":{"type":"overloaded_error","message":"the run reached its cap"}}')
            return
        r, w = os.pipe()
        cmd = ["curl", "-sS", "-N", "-i", "--suppress-connect-headers", "--proto", "=https", "-X", "POST", "--data-binary", "@-", "-H", "@/dev/fd/%d" % r,
               "--max-time", "900", state.args.upstream.rstrip("/") + self.path]
        if state.args.allow_http_upstream:
            cmd[cmd.index("=https")] = "=http,https"
        proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, pass_fds=(r,))
        os.close(r)
        with os.fdopen(w, "w") as hf:
            hf.write("\n".join(lines) + "\n")
        proc.stdin.write(body)
        proc.stdin.close()
        status, headers = self.read_head(proc.stdout)
        tokens = {}
        sent_head = False
        try:
            self.send_response(status or 502)
            for name, value in headers:
                if PASS_BACK.match(name):
                    self.send_header(name, value)
            self.end_headers()
            sent_head = True
            while True:
                chunk = proc.stdout.read1(65536)
                if not chunk:
                    break
                for k, v in USAGE.findall(chunk):
                    tokens[k.decode()] = max(tokens.get(k.decode(), 0), int(v))
                self.wfile.write(chunk)
                self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError):
            proc.kill()
        finally:
            proc.wait()
            state.log(dict(facts, path=path, size=len(body), auth=auth, auth_sha=auth_sha, status=status or 502, tokens=tokens, head_sent=sent_head))

    @staticmethod
    def read_head(stream):
        """curl's status line and headers (skipping any 1xx), as (status,
        [(name, value)])."""
        while True:
            line = stream.readline()
            if not line:
                return None, []
            m = re.match(rb"^HTTP/[0-9.]+ (\d{3})", line)
            if not m:
                return None, []
            status = int(m.group(1))
            headers = []
            while True:
                h = stream.readline()
                if not h or h in (b"\r\n", b"\n"):
                    break
                name, _, value = h.decode("latin-1").partition(":")
                headers.append((name.strip(), value.strip()))
            if status >= 200:
                return status, headers


class Server(http.server.ThreadingHTTPServer):
    daemon_threads = True


def main(argv):
    p = argparse.ArgumentParser()
    p.add_argument("--code", required=True)
    p.add_argument("--log", required=True)
    p.add_argument("--port-file", required=True)
    p.add_argument("--upstream", default="https://api.anthropic.com")
    p.add_argument("--key-file")
    p.add_argument("--max-requests", type=int, default=0)
    p.add_argument("--max-seconds", type=int, default=0)
    p.add_argument("--allow-http-upstream", action="store_true", help="tests only: an upstream on this machine over http")
    args = p.parse_args(argv)
    if args.allow_http_upstream and not re.match(r"^http://127\.0\.0\.1:\d+/?$", args.upstream):
        print("relay: --allow-http-upstream is for an upstream on 127.0.0.1 only", file=sys.stderr)
        return 2
    if not args.allow_http_upstream and not args.upstream.startswith("https://"):
        print("relay: the upstream must be https", file=sys.stderr)
        return 2
    server = Server(("127.0.0.1", 0), Handler)
    server.state = State(args)
    with open(args.port_file + ".tmp", "w") as f:
        f.write("%d\n" % server.server_address[1])
    os.replace(args.port_file + ".tmp", args.port_file)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
