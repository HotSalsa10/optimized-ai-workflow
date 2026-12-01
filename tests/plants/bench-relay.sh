#!/usr/bin/env bash
# Plants for tests/bench-relay.test.sh (step 10.3, more at 10.5): each break in the relay,
# tests/bench/tools/relay.py, made in a throwaway copy of the repo, turns
# the test red for its stated reason. The breaks are data: "=== NAME | FILE
# | REASON", the text OLD (in FILE exactly once), "---", the text NEW
# (tests/lib.sh, plant_data).
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=tests/lib.sh
. "$here/../lib.sh" || {
  echo "plants: cannot load tests/lib.sh; stopping before anything runs"
  exit 1
}

echo "plants: bench relay"
if ! command -v python3 >/dev/null 2>&1 || ! command -v curl >/dev/null 2>&1; then
  skip "the relay's plants: python3 or curl is not installed"
  echo "plants: bench relay: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
  exit 0
fi
work=$(new_sandbox_dir) || abort_sandbox
cat >"$work/plants.txt" <<'PLANTS-END'
=== the answer held back until it ends | tests/bench/tools/relay.py | a streamed answer passes through, its first part before the answer ends
                chunk = proc.stdout.read1(65536)
---
                chunk = proc.stdout.read()
=== one connection at a time | tests/bench/tools/relay.py | two slow answers run side by side
class Server(http.server.ThreadingHTTPServer):
    daemon_threads = True
---
class Server(http.server.HTTPServer):
    daemon_threads = True
=== any path forwarded | tests/bench/tools/relay.py | the relay refuses another path
        if not path.startswith("/") or path not in PATHS or query not in QUERIES:
---
        if not path.startswith("/") or query not in QUERIES:
=== any query forwarded | tests/bench/tools/relay.py | the relay refuses another query
        if not path.startswith("/") or path not in PATHS or query not in QUERIES:
---
        if not path.startswith("/") or path not in PATHS:
=== an absolute address forwarded | tests/bench/tools/relay.py | the relay refuses an absolute address
        path, _, query = self.path.partition("?")
---
        path, _, query = self.path.partition("?")
        if path.startswith("http://"):
            path = "/" + path.split("/", 3)[3]
=== a folded header passed on | tests/bench/tools/relay.py | the relay refuses a header that folds in a second line
            if BAD_VALUE.search(value):
---
            if False:
=== every header forwarded | tests/bench/tools/relay.py | the subscription route passes the client's Authorization through, and no Host, cookie or unknown header
            if not HEADER_OK.match(low):
                continue
---
            if low in ("host", "content-length", "connection"):
                continue
=== the client's key kept on the key route | tests/bench/tools/relay.py | the key route replaces every credential with the key file's
            if low == "authorization":
                if state.key is not None:
                    continue
---
            if low == "authorization":
=== a header's value logged | tests/bench/tools/relay.py | no log holds a credential or any of the request's text
            state.log(dict(facts, path=path, size=len(body), auth=auth, auth_sha=auth_sha, status=status or 502, tokens=tokens, head_sent=sent_head))
---
            state.log(dict(facts, path=path, size=len(body), auth=auth, auth_sha=auth_sha, status=status or 502, tokens=tokens, head_sent=sent_head, headers=lines))
=== the start-line flag not set | tests/bench/tools/relay.py | the log holds the model, the effort, the start line and its release
    facts = {"model": None, "effort": None, "method_active": START_LINE in body,
---
    facts = {"model": None, "effort": None, "method_active": False,
=== the start line's release not logged | tests/bench/tools/relay.py | the log holds the model, the effort, the start line and its release
START_VERSION = re.compile(rb"METHOD-ACTIVE (v[0-9][0-9A-Za-z.+-]{0,30})")
---
START_VERSION = re.compile(rb"METHOD-ACTIVE-NONE (v[0-9][0-9A-Za-z.+-]{0,30})")
=== the credential's hash not logged | tests/bench/tools/relay.py | the log holds the model, the effort, the start line and its release, the credential's kind and hash
                auth_sha = short_sha(value[7:] if value.lower().startswith("bearer ") else value)
---
                auth_sha = None
=== a GET answered | tests/bench/tools/relay.py | the relay refuses a GET
    def do_GET(self):
        self.refuse(404, "not a forwarded path")
---
    def do_GET(self):
        self.send_response(200)
        self.end_headers()
=== a CONNECT answered | tests/bench/tools/relay.py | the relay refuses a CONNECT
    def do_CONNECT(self):
        self.refuse(405, "CONNECT")
---
    def do_CONNECT(self):
        self.send_response(200)
        self.end_headers()
=== a refusal that still calls the API | tests/bench/tools/relay.py | nothing refused reached the API
    def refuse(self, status, why):
        self.server.state.log({"refused": why, "method": self.command})
---
    def refuse(self, status, why):
        subprocess.run(["curl", "-s", "-o", "/dev/null", "-X", "POST", self.server.state.args.upstream.rstrip("/") + "/v1/messages"])
        self.server.state.log({"refused": why, "method": self.command})
=== a server tool let through | tests/bench/tools/relay.py | the relay refuses a body that asks for a tool the API runs itself
    return any(isinstance(t, dict) and t.get("type") not in (None, "custom") for t in tools)
---
    return False
=== an MCP server let through | tests/bench/tools/relay.py | the relay refuses a body that asks for an MCP server
    if data.get("mcp_servers"):
        return True
---
    if False:
        return True
=== the client's own tools refused | tests/bench/tools/relay.py | a body with the client's own tools, and a count of tokens, are forwarded
    return any(isinstance(t, dict) and t.get("type") not in (None, "custom") for t in tools)
---
    return bool(tools)
=== the count of tokens not forwarded | tests/bench/tools/relay.py | a body with the client's own tools, and a count of tokens, are forwarded
PATHS = {"/v1/messages", "/v1/messages/count_tokens"}
---
PATHS = {"/v1/messages"}
=== the client's key forwarded on the subscription route | tests/bench/tools/relay.py | the subscription route passes the client's Authorization through, and no Host, cookie or unknown header
HEADER_OK = re.compile(r"^(?:authorization|
---
HEADER_OK = re.compile(r"^(?:authorization|x-api-key|
=== the client's key forwarded beside the relay's | tests/bench/tools/relay.py | the key route replaces every credential with the key file's
HEADER_OK = re.compile(r"^(?:authorization|
---
HEADER_OK = re.compile(r"^(?:authorization|x-api-key|
=== the request cap not kept | tests/bench/tools/relay.py | a run past its request cap gets 529
            if self.args.max_requests and self.count > self.args.max_requests:
                return False
---
            if False:
                return False
=== the rate-limit header not passed back | tests/bench/tools/relay.py | the rate-limit header comes back, and another header does not
PASS_BACK = re.compile(r"^(?:content-type|request-id|retry-after|x-should-retry|anthropic-ratelimit-unified-[a-z0-9-]+|anthropic-organization-id)$", re.IGNORECASE)
---
PASS_BACK = re.compile(r"^(?:content-type|request-id|retry-after|x-should-retry|x-other)$", re.IGNORECASE)
=== an http upstream allowed anywhere | tests/bench/tools/relay.py | the relay will not start with an upstream that is not https
    if not args.allow_http_upstream and not args.upstream.startswith("https://"):
---
    if False:
PLANTS-END
plant_data "$work/plants.txt" tests/bench-relay.test.sh only
drop_sandbox "$work" || true
echo "plants: bench relay: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
[ "$tests_fail" -eq 0 ]
