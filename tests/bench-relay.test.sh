#!/usr/bin/env bash
# Tests for the comparison's relay, tests/bench/tools/relay.py (step 10.3;
# docs/plans/step10.md S5, S6), against a stand-in for the API on this
# machine (tests/bench/tools/test-upstream.py), which records what it got:
# a streamed answer passes through, its first part before the answer ends,
# two slow answers side by side; only the two API paths are forwarded, and
# a CONNECT, an absolute address, another path, another query and a header
# that folds a second line in are refused; the client's Host, cookies and
# unknown headers are not forwarded; the subscription route passes the
# client's Authorization through and the key route replaces every
# credential with the key file's; the log holds the model, the effort, the
# start-line flag, the kind of credential and the tokens, and never a
# credential or any text; a run past its request cap gets 529; the
# rate-limit header comes back and others do not; and the relay will not
# start with an upstream that is not https unless it is on this machine
# for a test. Without python3 or curl every case is SKIPPED.
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=tests/lib.sh
. "$here/lib.sh" || {
  echo "tests: cannot load tests/lib.sh; stopping before anything runs"
  exit 1
}

echo "tests: bench relay"
root=$(repo_root)
tools="$root/tests/bench/tools"
if ! command -v python3 >/dev/null 2>&1 || ! command -v curl >/dev/null 2>&1; then
  skip "the relay: python3 or curl is not installed"
  echo "tests: bench relay: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
  exit 0
fi
work=$(new_sandbox_dir) || abort_sandbox
export PYTHONDONTWRITEBYTECODE=1
pids=""
cleanup() {
  for p in $pids; do kill "$p" 2>/dev/null; done
}
trap cleanup EXIT

# wait_port FILE: the port a server wrote, once it is there
wait_port() {
  i=0
  while [ ! -s "$1" ] && [ "$i" -lt 100 ]; do
    sleep 0.1
    i=$((i + 1))
  done
  cat "$1" 2>/dev/null
}

python3 "$tools/test-upstream.py" --port-file "$work/up.port" --seen "$work/seen.jsonl" --pause 2 &
pids="$pids $!"
up=$(wait_port "$work/up.port")
# relay NAME [OPTIONS...]: a relay to the stand-in; its port in $port
relay() {
  rname=$1
  shift
  python3 "$tools/relay.py" --code "$rname" --log "$work/$rname.log" --port-file "$work/$rname.port" \
    --upstream "http://127.0.0.1:$up" --allow-http-upstream "$@" &
  pids="$pids $!"
  port=$(wait_port "$work/$rname.port")
}

# the client: raw HTTP over a socket, so any request line and header can
# be sent; prints the status, then the seconds to the first byte of the
# body and to the end, then the body
# shellcheck disable=SC2016 # python code, expanded by python
client='
import socket, sys, time
port, raw = int(sys.argv[1]), sys.argv[2].encode().decode("unicode_escape").encode("latin-1")
s = socket.create_connection(("127.0.0.1", port))
t0 = time.monotonic()
s.sendall(raw)
data = b""; first = None
while True:
    chunk = s.recv(65536)
    if not chunk:
        break
    data += chunk
    if first is None and b"\r\n\r\n" in data and data.split(b"\r\n\r\n", 1)[1]:
        first = time.monotonic() - t0
end = time.monotonic() - t0
head, _, body = data.partition(b"\r\n\r\n")
print(head.split(b" ")[1].decode() if head else "none")
print("%.2f %.2f" % (first or end, end))
sys.stdout.write(body.decode("latin-1"))'
body='{"model":"claude-opus-5-5","effort":"xhigh","system":"METHOD-ACTIVE v1.0.0 a secret prompt line","messages":[{"role":"user","content":"the task text"}]}'
post() { printf 'POST %s HTTP/1.1\\r\\nHost: evil.example\\r\\nContent-Type: application/json\\r\\n%sContent-Length: %s\\r\\n\\r\\n%s' "$1" "$2" "${#body}" "$body"; }
# post_body PATH HEADERS BODY: the same with a body of its own
post_body() { printf 'POST %s HTTP/1.1\\r\\nHost: x\\r\\nContent-Type: application/json\\r\\n%sContent-Length: %s\\r\\n\\r\\n%s' "$1" "$2" "${#3}" "$3"; }
sub_headers='Authorization: Bearer sk-ant-oat01-dummytoken\r\nanthropic-beta: oauth-2025-04-20\r\nCookie: session=1\r\nX-Unknown: 1\r\n'

# the cases' names, for wanted: a plant runs only the cases its reason names
c_stream="a streamed answer passes through, its first part before the answer ends"
c_sub="the subscription route passes the client's Authorization through, and no Host, cookie or unknown header"
c_log="the log holds the model, the effort, the start line and its release, the credential's kind and hash, and the tokens"
c_key="the key route replaces every credential with the key file's"
c_nolog="no log holds a credential or any of the request's text"
relay sub
out=
if wanted_any "$c_stream" "$c_sub" "$c_log" "$c_nolog"; then
  out=$(python3 -c "$client" "$port" "$(post /v1/messages "$sub_headers")")
fi
n=$c_stream
if wanted "$n"; then
first=$(printf '%s\n' "$out" | sed -n 2p | cut -d' ' -f1)
total=$(printf '%s\n' "$out" | sed -n 2p | cut -d' ' -f2)
if [ "$(printf '%s\n' "$out" | sed -n 1p)" = 200 ] && printf '%s\n' "$out" | grep -q message_stop &&
  perl -e 'exit($ARGV[0] < 1.5 && $ARGV[1] >= 1.9 ? 0 : 1)' "$first" "$total"; then
  pass "$n (first part at ${first} s, end at ${total} s)"
else
  fail "$n" "$out"
fi
fi
n=$c_sub
# (a second request, with a key of the client's beside the bearer: the
# subscription route forwards the bearer and not the key)
if wanted "$n"; then python3 -c "$client" "$port" "$(post /v1/messages "${sub_headers}x-api-key: sk-ant-api03-clientkey\r\n")" >/dev/null; fi
# shellcheck disable=SC2016 # perl code, expanded by perl
seen_check='my %h = map { $_->[0] => $_->[1] } @{ (JSON::PP->new->decode((<STDIN>)[-1]))->{headers} };
  exit(($h{authorization} // "") eq "Bearer sk-ant-oat01-dummytoken" && ($h{"anthropic-beta"} // "") eq "oauth-2025-04-20"
    && !exists $h{cookie} && !exists $h{"x-unknown"} && !exists $h{"x-api-key"} && ($h{host} // "") eq "127.0.0.1:$ENV{UP}" ? 0 : 1)'
if ! wanted "$n"; then :; elif UP=$up perl -MJSON::PP -e "$seen_check" <"$work/seen.jsonl"; then pass "$n"; else fail "$n" "$(tail -n 1 "$work/seen.jsonl" 2>&1)"; fi
n=$c_log
# shellcheck disable=SC2016 # perl code, expanded by perl
log_check='my $e = JSON::PP->new->decode((<STDIN>)[0]); my $sha = substr(Digest::SHA::sha256_hex("sk-ant-oat01-dummytoken"), 0, 12);
  exit($e->{model} eq "claude-opus-5-5" && $e->{effort} eq "xhigh" && $e->{method_active} && ($e->{method_version} // "") eq "v1.0.0"
    && $e->{auth} eq "bearer" && ($e->{auth_sha} // "") eq $sha
    && $e->{tokens}{input_tokens} == 12 && $e->{tokens}{output_tokens} == 7 && $e->{status} == 200 && $e->{code} eq "sub" ? 0 : 1)'
if ! wanted "$n"; then :; elif perl -MJSON::PP -MDigest::SHA -e "$log_check" <"$work/sub.log"; then pass "$n"; else fail "$n" "$(tail -n 1 "$work/sub.log" 2>&1)"; fi

n="two slow answers run side by side"
if wanted "$n"; then
python3 -c "$client" "$port" "$(post /v1/messages "$sub_headers")" >"$work/a.out" &
a=$!
python3 -c "$client" "$port" "$(post /v1/messages "$sub_headers")" >"$work/b.out" &
b=$!
wait "$a" "$b"
ta=$(sed -n 2p "$work/a.out" | cut -d' ' -f2)
tb=$(sed -n 2p "$work/b.out" | cut -d' ' -f2)
if perl -e 'exit($ARGV[0] < 3.5 && $ARGV[1] < 3.5 ? 0 : 1)' "$ta" "$tb" && grep -q message_stop "$work/a.out" && grep -q message_stop "$work/b.out"; then
  pass "$n ($ta s and $tb s)"
else
  fail "$n" "$ta / $tb"
fi
fi

# (the refused requests are sent when their own case is kept, or the case
# that nothing refused reached the API)
c_none="nothing refused reached the API"
: >>"$work/seen.jsonl"
before=$(wc -l <"$work/seen.jsonl")
for c in "GET /v1/models HTTP/1.1\\r\\nHost: x\\r\\n\\r\\n:404:a GET" "CONNECT api.anthropic.com:443 HTTP/1.1\\r\\nHost: x\\r\\n\\r\\n:405:a CONNECT" \
  "$(post http://evil.example/v1/messages "$sub_headers"):404:an absolute address" "$(post /v1/complete "$sub_headers"):404:another path" \
  "$(post '/v1/messages?debug=1' "$sub_headers"):404:another query" \
  "$(post /v1/messages 'anthropic-beta: a\r\n x-evil: 1\r\n'):400:a header that folds in a second line"; do
  what=${c##*:}
  rest=${c%:*}
  code=${rest##*:}
  raw=${rest%:*}
  n="the relay refuses $what"
  if ! wanted_any "$n" "$c_none"; then continue; fi
  got=$(python3 -c "$client" "$port" "$raw" | sed -n 1p)
  if ! wanted "$n"; then continue; fi
  if [ "$got" = "$code" ]; then pass "$n"; else fail "$n" "status $got, wanted $code"; fi
done
tool_body='{"model":"claude-opus-5-5","messages":[],"tools":[{"type":"web_fetch_20250910","name":"web_fetch"}]}'
mcp_body='{"model":"claude-opus-5-5","messages":[],"mcp_servers":[{"type":"url","url":"https://example.invalid/mcp","name":"x"}]}'
for c in "$tool_body:a body that asks for a tool the API runs itself" "$mcp_body:a body that asks for an MCP server"; do
  what=${c##*:}
  n="the relay refuses $what"
  if ! wanted_any "$n" "$c_none"; then continue; fi
  got=$(python3 -c "$client" "$port" "$(post_body /v1/messages "$sub_headers" "${c%:*}")" | sed -n 1p)
  if ! wanted "$n"; then continue; fi
  if [ "$got" = 403 ] && grep -q '"refused": "a server tool or MCP server"' "$work/sub.log"; then pass "$n"; else fail "$n" "status $got"; fi
done
n=$c_none
if ! wanted "$n"; then :; elif [ "$(wc -l <"$work/seen.jsonl")" = "$before" ]; then pass "$n"; else fail "$n" "$(tail -n 1 "$work/seen.jsonl")"; fi

n="a body with the client's own tools, and a count of tokens, are forwarded"
if wanted "$n"; then
  own='{"model":"claude-opus-5-5","messages":[],"tools":[{"name":"Bash","description":"x","input_schema":{"type":"object"}}]}'
  a=$(python3 -c "$client" "$port" "$(post_body /v1/messages "$sub_headers" "$own")" | sed -n 1p)
  b=$(python3 -c "$client" "$port" "$(post_body /v1/messages/count_tokens "$sub_headers" "$own")" | sed -n 1p)
  if [ "$a" = 200 ] && [ "$b" = 200 ] && tail -n 1 "$work/seen.jsonl" | grep -q '"path": "/v1/messages/count_tokens"'; then pass "$n"; else fail "$n" "statuses $a, $b"; fi
fi

n="the rate-limit header comes back, and another header does not"
if wanted "$n"; then
hdrs=$(curl -sS -D - -o /dev/null -X POST -H 'content-type: application/json' --data-binary "$body" "http://127.0.0.1:$port/v1/messages" 2>&1)
if printf '%s\n' "$hdrs" | grep -qi '^anthropic-ratelimit-unified-status: allowed' && ! printf '%s\n' "$hdrs" | grep -qi '^x-other:'; then
  pass "$n"
else
  fail "$n" "$hdrs"
fi
fi

printf 'sk-ant-api03-dummykey\n' >"$work/key"
: >>"$work/key.log"
if wanted_any "$c_key" "$c_nolog"; then
  relay key --key-file "$work/key"
  python3 -c "$client" "$port" "$(post /v1/messages 'Authorization: Bearer sk-ant-oat01-dummytoken\r\nx-api-key: sk-ant-api03-clientkey\r\n')" >/dev/null
fi
n=$c_key
# shellcheck disable=SC2016 # perl code, expanded by perl
key_check='my @h = @{ (JSON::PP->new->decode((<STDIN>)[-1]))->{headers} }; my @keys = map { $_->[1] } grep { $_->[0] eq "x-api-key" } @h;
  exit(@keys == 1 && $keys[0] eq "sk-ant-api03-dummykey" && !(grep { $_->[0] eq "authorization" } @h) ? 0 : 1)'
if ! wanted "$n"; then :; elif perl -MJSON::PP -e "$key_check" <"$work/seen.jsonl" && grep -q '"auth": "relay-key"' "$work/key.log"; then pass "$n"; else fail "$n" "$(tail -n 1 "$work/seen.jsonl")"; fi

n=$c_nolog
if wanted "$n"; then
  found=$(grep -l -e sk-ant- -e 'secret prompt line' -e 'the task text' -e 'METHOD-ACTIVE v1' "$work/sub.log" "$work/key.log")
  if [ -z "$found" ] && [ -s "$work/sub.log" ] && [ -s "$work/key.log" ]; then pass "$n"; else fail "$n" "$found"; fi
fi

n="a run past its request cap gets 529, logged as over the cap"
if wanted "$n"; then
  relay cap --max-requests 1
  python3 -c "$client" "$port" "$(post /v1/messages "$sub_headers")" >/dev/null
  second=$(python3 -c "$client" "$port" "$(post /v1/messages "$sub_headers")" | sed -n 1p)
  if [ "$second" = 529 ] && grep -q '"status": "over-cap"' "$work/cap.log"; then pass "$n"; else fail "$n" "status $second"; fi
fi

n="the relay will not start with an upstream that is not https, but for a test on this machine"
if wanted "$n"; then
# (each must refuse at once, exit 2; one that starts is stopped after 5 s)
perl -e 'alarm 5; exec @ARGV' python3 "$tools/relay.py" --code x --log "$work/x.log" --port-file "$work/x.port" --upstream http://example.invalid 2>/dev/null
r1=$?
perl -e 'alarm 5; exec @ARGV' python3 "$tools/relay.py" --code x --log "$work/x.log" --port-file "$work/x.port" --upstream http://example.invalid --allow-http-upstream 2>/dev/null
r2=$?
if [ "$r1" = 2 ] && [ "$r2" = 2 ]; then pass "$n"; else fail "$n" "exit $r1 and $r2, wanted 2 and 2"; fi
fi

cleanup
pids=""
drop_sandbox "$work"
echo "tests: bench relay: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
[ "$tests_fail" -eq 0 ]
