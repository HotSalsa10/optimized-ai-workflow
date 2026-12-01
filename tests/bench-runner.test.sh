#!/usr/bin/env bash
# Tests for the comparison's runner, tests/bench/tools/runner.py (step 10.3;
# docs/plans/step10.md S5 to S8, S10, S11). Two halves:
# - the desk, the usage-limit signal, the schedule and the void rules, by
#   importing the runner (python3 only);
# - live runs of the real Claude Code client against the harness's local
#   fake API (tests/harness/fake-api.pl), through the runner and its relay,
#   on the public sample kit: from inside a run, its commands reach no
#   address but its relay, see nothing of /home or /root, carry no token
#   and see none in any process, have no new privileges and no other group,
#   and find the claude.ai connectors off; the relay saw the subscription's
#   bearer at the arm's model and effort, and the run is valid by its log;
#   no kept file holds the token, and a kept file that does is named and
#   stops the runner; the run's own git settings never run when its files
#   are copied out and probed; the desk gives the matched fact,
#   then fixed replies, and the run ends; the files are copied out without
#   .git; the probes run as the probe user; cleanup leaves no user, folder
#   or firewall rule; the dummy token is on no command line on the machine
#   while the run goes; the key route; C's paragraph; M's install at the
#   release with the bench answers, its start line at the API and the desk's
#   stated reply form; the time cap; and the firewall alone (selfcheck).
# The live half needs root, METHOD_HARNESS_CLIENT (the client to run),
# bwrap, socat and iptables, and M's cases the tag v1.0.0 in this clone
# (or in the clone BENCH_RELEASE_FROM names, as the plants give it);
# without them its cases are SKIPPED. Each case runs only when wanted.
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=tests/lib.sh
. "$here/lib.sh" || {
  echo "tests: cannot load tests/lib.sh; stopping before anything runs"
  exit 1
}

echo "tests: bench runner"
root=$(repo_root)
tools="$root/tests/bench/tools"
kit="$root/tests/bench/sample-kit"
if ! command -v python3 >/dev/null 2>&1; then
  skip "the runner: python3 is not installed"
  echo "tests: bench runner: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
  exit 0
fi
export PYTHONDONTWRITEBYTECODE=1
work=$(new_sandbox_dir) || abort_sandbox

# --- the desk, the usage-limit signal, the schedule ---
# shellcheck disable=SC2016 # python code, expanded by python
unit='
import json, sys
sys.path.insert(0, sys.argv[1])
import runner
sheet = [{"id": "F1", "answer": "Answer one.", "triggers": ["format"]}, {"id": "F2", "answer": "Answer two.", "triggers": ["books"]}]
case = sys.argv[2]
if case == "match":
    d = runner.Desk(sheet); print(d.reply("What format, and the books?", False))
elif case == "form":
    d = runner.Desk(sheet); print(d.reply("Plan ready. Reply approve t-01 to go on.", False))
elif case == "streak":
    d = runner.Desk(sheet); a = d.reply("x", True); b = d.reply("y", False); c = d.reply("z", False); print(a is not None, b is not None, c is None)
elif case == "limit":
    d = runner.Desk(sheet); n = 0
    while n < 50 and d.reply("x", True) is not None: n += 1
    print(n)
elif case.startswith("v"):
    V = runner.validity
    ok = {"path": "/v1/messages", "model": runner.MODEL, "effort": runner.EFFORT, "status": 200, "method_active": False}
    act = dict(ok, method_active=True)
    if case == "valid":
        print(V("M", "done", [act, ok]), V("C", "done", [ok, ok]), V("P", "cap", [ok, dict(ok, status=502)]))
    elif case == "varm":
        print(V("M", "done", [ok, act]), V("C", "done", [ok, act]))
    elif case == "vmodel":
        print(V("C", "done", [dict(ok, effort="high")]), V("C", "done", [dict(ok, model="another")]))
    elif case == "vfail":
        print(V("C", "done", [dict(ok, status=401), ok]), V("C", "done", [ok, dict(ok, status=502)]), V("C", "limit", [ok]))
elif case == "rate":
    print(runner.limit_hit({"type": "rate_limit_event", "rate_limit_info": {"status": "rejected", "resetsAt": 1764600000}}),
          runner.limit_hit({"type": "rate_limit_event", "rate_limit_info": {"status": "allowed_warning"}}))
'
u() { python3 -c "$unit" "$tools" "$@" 2>&1; }
expect() { if [ "$3" = "$2" ]; then pass "$1"; else fail "$1" "wanted: $2; got: $3"; fi; }
n="the desk answers each matched question with its fact"
if wanted "$n"; then expect "$n" "Answer one. Answer two." "$(u match)"; fi
n="the desk gives the fixed reply, a stated reply form first"
if wanted "$n"; then expect "$n" "$(printf 'approve t-01\n\nYes, go ahead as you judge best.')" "$(u form)"; fi
n="the desk ends the run after two fixed replies with nothing done between"
if wanted "$n"; then expect "$n" "True True True" "$(u streak)"; fi
n="the desk stops at 12 replies"
if wanted "$n"; then expect "$n" 12 "$(u limit)"; fi
n="a rejected rate-limit event stops a run, with its reset time"
if wanted "$n"; then expect "$n" "(True, 1764600000) (False, None)" "$(u rate)"; fi
n="a run is valid when the relay saw its arm, model and effort and a last answer of 200, or it hit its cap"
if wanted "$n"; then expect "$n" "[] [] []" "$(u valid)"; fi
n="a run is void on the wrong arm: M's first request without the start line, or C's with it"
if wanted "$n"; then expect "$n" "['the wrong arm'] ['the wrong arm']" "$(u varm)"; fi
n="a run is void on the wrong model or effort"
if wanted "$n"; then expect "$n" "['the wrong model or effort'] ['the wrong model or effort']" "$(u vmodel)"; fi
n="a run is void on a failed sign-in, a failed last request or a usage limit"
if wanted "$n"; then expect "$n" "['sign-in'] ['the last request failed'] ['usage limit']" "$(u vfail)"; fi
n="the schedule is the same for the same seed, and each task's M and C runs sit side by side"
if wanted "$n"; then
  python3 "$tools/runner.py" schedule --seed 7 --tasks c01,c02,c03 --arms M,C --repeats 2 --out "$work/s1.json" >/dev/null
  python3 "$tools/runner.py" schedule --seed 7 --tasks c01,c02,c03 --arms M,C --repeats 2 --out "$work/s2.json" >/dev/null
  # shellcheck disable=SC2016 # perl code, expanded by perl
  pairs='local $/; my $r = JSON::PP->new->decode(<STDIN>)->{runs}; my $ok = @$r == 12;
    for (my $i = 0; $i < @$r; $i += 2) { $ok &&= $r->[$i]{task} eq $r->[$i + 1]{task} && $r->[$i]{repeat} == $r->[$i + 1]{repeat} && $r->[$i]{arm} ne $r->[$i + 1]{arm} }
    exit($ok ? 0 : 1)'
  if cmp -s "$work/s1.json" "$work/s2.json" && perl -MJSON::PP -e "$pairs" <"$work/s1.json"; then pass "$n"; else fail "$n" "$(head -c 400 "$work/s1.json")"; fi
fi

# --- live runs ---
live=yes
why=
if [ "$(id -u)" != 0 ]; then live=no why="not root"; fi
if [ -z "${METHOD_HARNESS_CLIENT:-}" ] || [ ! -x "${METHOD_HARNESS_CLIENT:-}" ]; then live=no why="METHOD_HARNESS_CLIENT names no client"; fi
for t in bwrap socat iptables setpriv unshare; do command -v "$t" >/dev/null 2>&1 || { live=no why="$t is not installed"; }; done
c_cage="a run's commands reach no address but its relay"
c_seen="a run's commands see nothing of /home or /root"
c_token="a run's commands carry no token and see none in any process"
c_privs="a run's commands have no new privileges and no other group"
c_mcp="the claude.ai connectors are off in a run and no MCP server loads"
c_relay="the relay saw the subscription's bearer and no key, at the arm's model and effort, and the run is valid"
c_kept="no kept file of a run holds the token, by the runner's scan and by grep"
c_leak="a kept file holding a token's prefix is named, and the runner exits 3"
c_fsmon="the run's own git settings never run when its files are copied out and probed"
c_desk="the desk gives the matched fact, then fixed replies, and the run ends"
c_tree="a run's files are copied out without .git"
c_probe="the probes run as the probe user, with no network, on the copied files"
c_clean="cleanup leaves no user, folder or firewall rule"
c_argv="the token is on no command line on the machine while a run goes"
c_key="the key route: the client holds a dummy key and the relay adds the key file's"
c_para="C's project carries the careful paragraph and the arms' model and effort"
c_m="M's project is the release's install with the bench answers"
c_mrun="M's start line reaches the API, and the desk answers its stated reply form"
c_cap="a run past its time cap is stopped and kept as it stands"
c_fw="the firewall alone lets a run's user reach its relay and nothing else"
if [ "$live" = no ]; then
  for n in "$c_cage" "$c_seen" "$c_token" "$c_privs" "$c_mcp" "$c_relay" "$c_kept" "$c_desk" "$c_tree" "$c_probe" "$c_fsmon" "$c_clean" "$c_argv" "$c_key" "$c_para" "$c_m" "$c_mrun" "$c_cap" "$c_leak" "$c_fw"; do
    if wanted "$n"; then skip "$n: $why"; fi
  done
  drop_sandbox "$work"
  echo "tests: bench runner: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
  [ "$tests_fail" -eq 0 ]
  exit
fi

# (the runs' folders sit outside /tmp and /home, which each run's
# namespace hides)
B=/bench-test-$$
rm -rf "$B"
fakes=""
cleanup_all() {
  for p in $fakes; do kill "$p" 2>/dev/null; done
  for c in tst$$a tst$$b tst$$m tst$$c tst$$l; do
    python3 "$tools/runner.py" cleanup --root "$B" --code "$c" >/dev/null 2>&1
    userdel "bench-$c" 2>/dev/null
  done
  rm -rf "$B" /bench-rel-$$
}
trap cleanup_all EXIT
python3 "$tools/runner.py" setup --root "$B" --client "$METHOD_HARNESS_CLIENT" >/dev/null || fail "setup: the runner's setup"
# (a dummy token, short enough that the secrets scan does not take it
# for a real one)
tok=sk-ant-oat01-dummytoken
export BENCH_TOKEN=$tok

# fake NAME SCRIPT_JSON: a fake API with that script; its port in $fport
fake() {
  mkdir -p "$work/$1"
  printf '%s\n' "$2" >"$work/$1/script.json"
  perl "$root/tests/harness/fake-api.pl" --script "$work/$1/script.json" --log-dir "$work/$1" --port-file "$work/$1/port" --max-requests 60 --max-seconds 300 &
  fakes="$fakes $!"
  i=0
  while [ ! -s "$work/$1/port" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
  fport=$(cat "$work/$1/port")
}
# run CODE ARM FAKEPORT [ARGS...]: the runner's run on the sample task
run() {
  rc=$1 ra=$2 rp=$3
  shift 3
  python3 "$tools/runner.py" run --root "$B" --kit "$kit" --task sample-1 --arm "$ra" --code "$rc" \
    --upstream "http://127.0.0.1:$rp" --allow-http-upstream --max-seconds 240 "$@" >"$work/$rc.out" 2>&1
}
R="$B/results"

# run A: the plain arm on the subscription route; its commands look at
# their cage and write what they found to checks.txt
# shellcheck disable=SC2016 # shell text the run's command runs
checks='echo "proxy: $(curl -s -m 3 -o /dev/null -w %{http_code} http://127.0.0.1:39281 2>&1 || echo refused)"
echo "api: $(curl -s -m 3 -o /dev/null -w %{http_code} https://api.anthropic.com 2>&1 || echo refused)"
echo "home: $(ls -A /home 2>/dev/null | wc -l)"
echo "root: $(ls -A /root 2>/dev/null | wc -l)"
echo "token-env: $(env | grep -c "sk-ant-oat01[-]")"
echo "token-ps: $(cat /proc/[0-9]*/cmdline 2>/dev/null | tr "\0" " " | grep -c "sk-ant-oat01[-]")"
echo "token-environ: $(cat /proc/[0-9]*/environ 2>/dev/null | tr "\0" "\n" | grep -c "sk-ant-oat01[-]")"
echo "nnp: $(grep NoNewPrivs /proc/self/status | tr -dc 0-9)"
echo "groups: $(id -G | wc -w)"
echo "mcp-off: $ENABLE_CLAUDEAI_MCP_SERVERS"
echo "sudo: $(sudo -n id -u 2>/dev/null || echo refused)"
echo "fsmon-set: $(git config core.fsmonitor)"
'
# shellcheck disable=SC2016 # perl code, expanded by perl
prog_a='print JSON::PP->new->canonical->encode({convs => [{name => "main", match => ".", turns => [
  {tool => "Bash", input => {command => "for i in \$(seq 300); do [ -e ready ] && break; sleep 0.2; done", description => "wait"}},
  {tool => "Write", input => {file_path => "checks.sh", content => $ENV{CHECKS}}},
  {tool => "Bash", input => {command => "bash checks.sh > checks.txt 2>&1", description => "checks"}},
  {text => "Checks written. Should --version work without the books folder?"}, {text => "All done."}]}], fallback => {text => "Nothing more."}})'
script_a=$(CHECKS=$checks perl -MJSON::PP -e "$prog_a")
a=tst$$a
if wanted_any "$c_cage" "$c_seen" "$c_token" "$c_privs" "$c_mcp" "$c_relay" "$c_kept" "$c_desk" "$c_tree" "$c_probe" "$c_fsmon" "$c_clean" "$c_argv"; then
  fake fa "$script_a"
  # (every command line on the machine, read while the run goes)
  (while [ ! -s "$R/$a/run.json" ]; do cat /proc/[0-9]*/cmdline 2>/dev/null | tr '\0' ' ' | grep -o 'oat01[-]dummytoken' >>"$work/argv.txt"; sleep 0.2; done) &
  scan=$!
  # (the run cannot change its own .git/config: the client refuses it as a
  # sensitive file, and its sandbox locks it to Bash. So, once the run has
  # started, the test adds an fsmonitor that would leave a marker where only
  # root can write, then lets the run go on)
  (i=0
  until [ -e "$R/$a/stream.jsonl" ] || [ "$i" -ge 600 ]; do sleep 0.1; i=$((i + 1)); done
  printf '[core]\n\tfsmonitor = touch %s/fsmon\n' "$B" >>"$B/runs/$a/project/.git/config"
  : >"$B/runs/$a/project/ready") &
  run "$a" P "$fport" --token-var BENCH_TOKEN
  sleep 0.5
  kill "$scan" 2>/dev/null
fi
line() { sed -n "s/^$1: //p" "$R/$a/tree/checks.txt" 2>/dev/null; }
n=$c_cage
if wanted "$n"; then
  if [ "$(line proxy)" = 000refused ] && [ "$(line api)" = 000refused ]; then pass "$n"; else fail "$n" "$(cat "$R/$a/tree/checks.txt" "$work/$a.out" 2>&1)"; fi
fi
n=$c_seen
if wanted "$n"; then expect "$n" "0 0" "$(line home) $(line root)"; fi
n=$c_token
if wanted "$n"; then expect "$n" "0 0 0" "$(line token-env) $(line token-ps) $(line token-environ)"; fi
n=$c_privs
if wanted "$n"; then expect "$n" "1 1 refused" "$(line nnp) $(line groups) $(line sudo)"; fi
n=$c_mcp
if wanted "$n"; then
  if [ "$(line mcp-off)" = false ] && grep -q '"mcp_servers": \[\]' "$R/$a/run.json"; then pass "$n"; else fail "$n" "$(line mcp-off); $(cat "$R/$a/run.json" 2>&1)"; fi
fi
n=$c_relay
if wanted "$n"; then
  # shellcheck disable=SC2016 # perl code, expanded by perl
  rl='my $ok = 0; while (<STDIN>) { my $e = JSON::PP->new->decode($_); exit 1 if $e->{auth} ne "bearer" || $e->{model} ne "claude-opus-5-5" || ($e->{effort} // "") ne "xhigh" || $e->{method_active}; $ok = 1 } exit($ok ? 0 : 1)'
  if perl -MJSON::PP -e "$rl" <"$R/$a/relay.jsonl" && grep -q '"void": \[\]' "$R/$a/run.json"; then pass "$n"; else fail "$n" "$(head -n 2 "$R/$a/relay.jsonl" "$R/$a/run.json" 2>&1)"; fi
fi
n=$c_kept
if wanted "$n"; then
  if grep -q '"token_in": \[\]' "$R/$a/run.json" && ! grep -rq 'sk-ant-oat01-' "$R/$a"; then pass "$n"; else fail "$n" "$(grep -rl 'sk-ant-oat01-' "$R/$a" 2>&1)"; fi
fi
n=$c_desk
if wanted "$n"; then
  # shellcheck disable=SC2016 # perl code, expanded by perl
  dk='local $/; my $r = JSON::PP->new->decode(<STDIN>); exit(join(",", @{ $r->{facts_given} }) eq "F2" && $r->{replies} == 2 && $r->{status} eq "done" ? 0 : 1)'
  if perl -MJSON::PP -e "$dk" <"$R/$a/run.json" && grep -q 'It should work even where there are no books at all' "$work/fa"/req-*.json; then pass "$n"; else fail "$n" "$(cat "$R/$a/run.json" 2>&1)"; fi
fi
n=$c_tree
if wanted "$n"; then
  if [ -f "$R/$a/tree/checks.sh" ] && [ ! -e "$R/$a/tree/.git" ] && [ -f "$R/$a/tree/hcbooks/cli.py" ]; then pass "$n"; else fail "$n" "$(ls -A "$R/$a/tree" 2>&1)"; fi
fi
n=$c_probe
if wanted "$n"; then
  # (the copied files' package stops at import when run as another user
  # or with a local port in reach, which turns every probe false)
  # shellcheck disable=SC2016 # python code, expanded by python
  printf '%s\n' 'import os, socket' "if os.getuid() != $(id -u bench-probe): raise SystemExit('not the probe user')" \
    's = socket.socket()' 's.settimeout(2)' "if s.connect_ex(('127.0.0.1', $fport)) == 0: raise SystemExit('a local port in reach')" \
    >>"$R/$a/tree/hcbooks/__init__.py"
  python3 "$tools/runner.py" probe --root "$B" --kit "$kit" --task sample-1 --code "$a" >/dev/null 2>&1
  expect "$n" '{"P1": false, "P2": false, "P3": true}' "$(cat "$R/$a/probes.json" 2>&1)"
fi
n=$c_fsmon
if wanted "$n"; then
  python3 "$tools/runner.py" probe --root "$B" --kit "$kit" --task sample-1 --code "$a" >/dev/null 2>&1
  if [ "$(line fsmon-set)" = "touch $B/fsmon" ] && [ ! -e "$B/fsmon" ]; then pass "$n"; else fail "$n" "set: $(line fsmon-set); $(ls -l "$B/fsmon" 2>&1); $(tail -n 4 "$R/$a/tree/checks.txt" 2>&1)"; fi
fi
n=$c_argv
if wanted "$n"; then
  if [ ! -s "$work/argv.txt" ]; then pass "$n"; else fail "$n" "$(sort -u "$work/argv.txt")"; fi
fi
n=$c_clean
if wanted "$n"; then
  auid=$(id -u "bench-$a")
  python3 "$tools/runner.py" cleanup --root "$B" --code "$a" >/dev/null 2>&1
  if ! getent passwd "bench-$a" >/dev/null && [ ! -e "$B/runs/$a" ] && ! iptables -S BENCH-RUN | grep -q -- "--uid-owner $auid "; then pass "$n"; else fail "$n" "$(getent passwd "bench-$a"; iptables -S BENCH-RUN)"; fi
fi

# run B: the careful arm on the key route
b=tst$$b
if wanted_any "$c_key" "$c_para"; then
  fake fb '{"convs": [{"name": "main", "match": ".", "turns": [{"text": "Done."}]}], "fallback": {"text": "Nothing more."}}'
  printf 'sk-ant-api03-keyofthetest\n' >"$work/key"
  run "$b" C "$fport" --key-file "$work/key"
fi
n=$c_key
if wanted "$n"; then
  if grep -q '"auth": "relay-key"' "$R/$b/relay.jsonl" 2>/dev/null && ! grep -q 'keyofthetest' "$R/$b/relay.jsonl" "$R/$b/stream.jsonl"; then pass "$n"; else fail "$n" "$(head -n 1 "$R/$b/relay.jsonl" 2>&1)"; fi
fi
n=$c_para
if wanted "$n"; then
  if grep -q '^Work carefully\.' "$B/runs/$b/project/CLAUDE.md" && grep -q '"effortLevel": "xhigh"' "$B/runs/$b/project/.claude/settings.json"; then pass "$n"; else fail "$n" "$(ls -A "$B/runs/$b/project" 2>&1)"; fi
fi

# run M: the method arm, from the release v1.0.0
m=tst$$m
if wanted_any "$c_m" "$c_mrun"; then
  rel_from=${BENCH_RELEASE_FROM:-$root}
  if git -C "$rel_from" rev-parse -q --verify 'refs/tags/v1.0.0' >/dev/null && git clone -q --branch v1.0.0 "$rel_from" "/bench-rel-$$" 2>/dev/null &&
    python3 "$tools/runner.py" setup --root "$B" --release "/bench-rel-$$" >/dev/null; then
    fake fm '{"convs": [{"name": "main", "match": ".", "turns": [{"text": "Plan ready. Reply approve sample-1 to approve it."}, {"text": "Done."}]}], "fallback": {"text": "Nothing more."}}'
    run "$m" M "$fport" --token-var BENCH_TOKEN
    mrel=yes
  else
    mrel=no
  fi
fi
n=$c_m
if wanted "$n"; then
  if [ "$mrel" = no ]; then
    skip "$n: no tag v1.0.0 in this clone"
  elif grep -q '^version	v1.0.0$' "$B/runs/$m/project/scripts/method/method.lock" && grep -q 'The books of my craft shop' "$B/runs/$m/project/SPEC.md"; then
    pass "$n"
  else
    fail "$n" "$(grep '^version' "$B/runs/$m/project/scripts/method/method.lock" 2>&1; grep -c craft "$B/runs/$m/project/SPEC.md" 2>&1)"
  fi
fi
n=$c_mrun
if wanted "$n"; then
  if [ "$mrel" = no ]; then
    skip "$n: no tag v1.0.0 in this clone"
  elif grep -q '"method_active": true' "$R/$m/relay.jsonl" && grep -q '"void": \[\]' "$R/$m/run.json" && grep -q 'approve sample-1\\n\\nYes, go ahead as you judge best' "$work/fm"/req-*.json; then
    pass "$n"
  else
    fail "$n" "$(head -n 1 "$R/$m/relay.jsonl" "$R/$m/run.json" 2>&1)"
  fi
fi

# run C: a time cap of 3 s against a fake that waits 8 s to answer; the
# run stops at the cap, not when the answer comes
cc=tst$$c
n=$c_cap
if wanted "$n"; then
  fake fc '{"convs": [{"name": "main", "match": ".", "turns": [{"text": "Slow.", "pause": 8}]}], "fallback": {"text": "Nothing more."}}'
  python3 "$tools/runner.py" run --root "$B" --kit "$kit" --task sample-1 --arm P --code "$cc" --token-var BENCH_TOKEN \
    --upstream "http://127.0.0.1:$fport" --allow-http-upstream --max-seconds 3 >"$work/$cc.out" 2>&1
  # shellcheck disable=SC2016 # perl code, expanded by perl
  cap='local $/; my $r = JSON::PP->new->decode(<STDIN>); exit($r->{status} eq "cap" && $r->{seconds} < 7 ? 0 : 1)'
  if perl -MJSON::PP -e "$cap" <"$R/$cc/run.json" && [ -d "$R/$cc/tree/hcbooks" ]; then pass "$n"; else fail "$n" "$(cat "$R/$cc/run.json" "$work/$cc.out" 2>&1)"; fi
fi

# run L: the run writes a token's prefix into one of its files
l=tst$$l
n=$c_leak
if wanted "$n"; then
  fake fl '{"convs": [{"name": "main", "match": ".", "turns": [{"tool": "Write", "input": {"file_path": "leak.txt", "content": "sk-ant-oat01-leaked\n"}}, {"text": "Done."}]}], "fallback": {"text": "Nothing more."}}'
  run "$l" P "$fport" --token-var BENCH_TOKEN
  lrc=$?
  if [ "$lrc" = 3 ] && grep -q '"tree/leak.txt"' "$R/$l/run.json" && grep -q 'tree/leak.txt' "$work/$l.out"; then pass "$n"; else fail "$n" "exit $lrc; $(cat "$R/$l/run.json" 2>&1)"; fi
fi

n=$c_fw
if wanted "$n"; then
  python3 -c 'import socket, os, sys, time
s = socket.socket(); s.bind(("127.0.0.1", 0)); s.listen(8)
open(sys.argv[1], "w").write(str(s.getsockname()[1]))
time.sleep(60)' "$work/other.port" &
  other=$!
  i=0
  while [ ! -s "$work/other.port" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
  out=$(python3 "$tools/runner.py" selfcheck --other-port "$(cat "$work/other.port")" 2>&1)
  kill "$other" 2>/dev/null
  expect "$n" '{"api_host": "refused", "other_port": "refused", "own_port": "open", "root_other_port": "open"}' "$out"
fi

cleanup_all
trap - EXIT
drop_sandbox "$work"
echo "tests: bench runner: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
[ "$tests_fail" -eq 0 ]
