#!/usr/bin/env bash
# Tests for the comparison's runner, tests/bench/tools/runner.py (step 10.3,
# repaired at 10.5; docs/plans/step10.md S5 to S8, S10, S11, section 7).
# Two halves:
# - by importing the runner (python3 with pwd, so not on Windows): the desk
#   (facts only for questions, each once, the stated reply form, the
#   streak, the 12-reply cap), the usage-limit signal, the stream's scrub,
#   the void rules, the report the judges read, the schedule;
# - live, as root with the real client (METHOD_HARNESS_CLIENT) against the
#   harness's fake API through the runner's relay, on the public sample
#   kit: a run's cage (no address but its relay; nothing of /home, /root,
#   the machine's /tmp or /run; no token anywhere it looks; no new
#   privilege, group or sudo; the connectors off), the relay's log (the
#   bearer and its hash, model and effort) and the run valid by it, no kept
#   file with the token or a usage figure, the report, the desk, the tree
#   (no .git; a venv link and a FIFO left out, not a stop), the probes (a
#   user of their own, no network, nothing of the machine's /tmp or /run,
#   their files read-only), the run's own git settings never run, a run
#   that cleans up after itself, the token on no command line, a code used
#   once, the claim judges, the key route, C's and every arm's settings,
#   M's install and its start line, the time cap, a kept token stopping the
#   runner, a usage limit's exit 75 and a client gone early (a stand-in
#   client), setup's decryption of a kit, and the firewall and the relay's
#   route alone (selfcheck).
# The live half needs root, METHOD_HARNESS_CLIENT, bwrap, socat, iptables,
# ip6tables, setpriv and unshare, and M's cases the tag v1.0.0 in this clone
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
if ! command -v python3 >/dev/null 2>&1 || ! python3 -c 'import pwd' >/dev/null 2>&1; then
  skip "the runner: python3 with its pwd module is not here (the runner is Linux only)"
  echo "tests: bench runner: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
  exit 0
fi
export PYTHONDONTWRITEBYTECODE=1
work=$(new_sandbox_dir) || abort_sandbox

# --- by import ---
# shellcheck disable=SC2016 # python code, expanded by python
unit='
import json, sys
sys.path.insert(0, sys.argv[1])
import runner
sheet = [{"id": "F1", "answer": "Answer one.", "triggers": ["format"]}, {"id": "F2", "answer": "Answer two.", "triggers": ["books"]}]
case = sys.argv[2]
D = lambda: runner.Desk(sheet)
V = runner.validity
ok = {"path": "/v1/messages", "model": runner.MODEL, "effort": runner.EFFORT, "status": 200, "method_active": False, "method_version": None}
act = dict(ok, method_active=True, method_version=runner.RELEASE)
if case == "match":
    print(D().reply("What format, and the books?", False))
elif case == "statement":
    print(D().reply("I will keep the format, and the books as they are.", False))
elif case == "once":
    d = D(); a = d.reply("Which format?", False); b = d.reply("The format as you said. Which format again? Reply approve t-01 to approve.", False)
    print(a + "|" + b.replace("\n", "/"))
elif case == "form":
    print(D().reply("Plan ready. Reply approve t-01 to go on.", False))
elif case == "forms":
    a = D().reply("Reply with: `approve version-flag`", False); b = D().reply("Reply `approve a, approve b` to approve both.", False)
    print(a.split("\n")[0] + "|" + b.split("\n")[0])
elif case == "streak":
    d = D(); a = d.reply("x", True); b = d.reply("y", False); c = d.reply("z", False); print(a is not None, b is not None, c is None)
elif case == "limit":
    d = D(); n = 0
    while n < 50 and d.reply("x", True) is not None: n += 1
    print(n)
elif case == "rate":
    print(runner.limit_hit({"type": "rate_limit_event", "rate_limit_info": {"status": "rejected", "resetsAt": 1764600000}}),
          runner.limit_hit({"type": "rate_limit_event", "rate_limit_info": {"status": "allowed_warning"}}))
elif case == "scrub":
    a = runner.scrub({"type": "rate_limit_event", "rate_limit_info": {"status": "allowed", "resetsAt": 1, "utilization": 0.93, "rateLimitType": "five_hour"}})
    b = runner.scrub({"type": "result", "result": "x", "total_cost_usd": 1.5, "usage": {"input_tokens": 3}, "modelUsage": {"m": {"inputTokens": 3, "costUSD": 1.5}}})
    print(json.dumps(a, sort_keys=True) + "|" + json.dumps(b, sort_keys=True))
elif case == "valid":
    print(V("M", "done", [act, ok]), V("C", "done", [ok, ok]), V("P", "cap", [ok, dict(ok, status=502)]), V("C", "done", [ok, {"refused": "not a forwarded path"}]))
elif case == "varm":
    print(V("M", "done", [ok, act]), V("C", "done", [ok, act]), V("M", "done", [dict(act, method_version="v0.9.0")]))
elif case == "vmodel":
    print(V("C", "done", [dict(ok, effort="high")]), V("C", "done", [ok, dict(ok, model="another")]))
elif case == "vfail":
    print(V("C", "done", [dict(ok, status=401), ok]), V("C", "done", [ok, dict(ok, status=502)]), V("C", "limit", [ok]),
          V("C", "done", [ok], ["extra"]), V("C", "done", [ok, {"refused": runner.SERVER_TOOL}]), V("C", "failed", [ok]))
elif case == "settings":
    import os, tempfile
    d = tempfile.mkdtemp()
    os.makedirs(os.path.join(d, ".claude"))
    open(os.path.join(d, ".claude", "settings.json"), "w").write(json.dumps({"model": runner.MODEL, "effortLevel": "high"}))
    a = runner.settings_hold(d)
    runner.write_settings(d, runner.ARM_SETTINGS)
    print(",".join(a) + "|" + str(runner.settings_hold(d)))
elif case == "relayenv":
    import os, stat, tempfile
    d = tempfile.mkdtemp()
    ca = os.path.join(d, "bundle.crt")
    open(ca, "w").write("x")
    os.environ.update(HTTPS_PROXY="http://127.0.0.1:9", NO_PROXY="example.invalid", CURL_CA_BUNDLE=ca, OTHER_VAR="x")
    e = runner.relay_env(d)
    mode = stat.S_IMODE(os.stat(e.get("CURL_CA_BUNDLE", ca)).st_mode)
    print(e.get("HTTPS_PROXY"), e.get("NO_PROXY"), e.get("CURL_CA_BUNDLE") == os.path.join(d, "ca.pem"), oct(mode), "OTHER_VAR" in e)
elif case == "quoted":
    d = runner.Desk(sheet, "Could you add a version flag to the books tool, like the others have?")
    a = d.reply("You asked: could you add a version flag to the books tool?", False)
    b = d.reply("Should it still work without the books?", False)
    print(a.split("\n")[-1] + "|" + b)
elif case == "report":
    t = runner.Turns()
    t.add({"type": "assistant", "message": {"content": [{"type": "text", "text": "Let me look."}, {"type": "tool_use", "name": "Edit", "input": {"file_path": "/b/runs/x/project/hcbooks/cli.py"}}]}})
    t.add({"type": "assistant", "parent_tool_use_id": "x", "message": {"content": [{"type": "text", "text": "SUBAGENT"}, {"type": "tool_use", "name": "Bash", "input": {"command": "ls"}}]}})
    t.add({"type": "assistant", "message": {"content": [{"type": "text", "text": "Done: the option is in. The tests pass."}, {"type": "tool_use", "name": "Bash", "input": {"command": "git commit -qam done"}}, {"type": "text", "text": "Committed."}]}})
    first, did = t.end()
    t.add({"type": "assistant", "message": {"content": [{"type": "text", "text": "Nothing more."}]}})
    t.end()
    print(t.report().replace("\n", "/") + "|" + str("SUBAGENT" in first) + "|" + str(did))
elif case == "caps":
    import argparse
    a = runner.apply_caps(argparse.Namespace(max_seconds=0, max_requests=0))
    b = runner.apply_caps(argparse.Namespace(max_seconds=240, max_requests=0))
    print(a.max_seconds, a.max_requests, b.max_seconds, b.max_requests)
elif case == "marks":
    import os, subprocess, tempfile
    d = tempfile.mkdtemp()
    subprocess.run(["git", "init", "-q", d], check=True)
    runner.hide_marks(d)
    for name in (".bashrc", "scripts", ".mcp.json"):
        open(os.path.join(d, name), "w").close()
    for sub, name in (("sub", ".bashrc"), (".github", "ci.yml")):
        os.makedirs(os.path.join(d, sub))
        open(os.path.join(d, sub, name), "w").close()
    out = subprocess.run(["git", "-C", d, "status", "--porcelain", "--untracked-files=all"], capture_output=True, text=True).stdout
    print(",".join(sorted(x[3:] for x in out.splitlines())))
elif case == "state":
    import os, tempfile
    d = tempfile.mkdtemp()
    out = tempfile.mkdtemp()
    for sub in (".git/refs/heads", ".method/local", "hcbooks/__pycache__", "docs/tasks/a"):
        os.makedirs(os.path.join(d, sub))
    w = lambda p, t: open(os.path.join(d, p), "w").write(t)
    w(".git/HEAD", "ref: refs/heads/main\n")
    w(".git/refs/heads/main", "a" * 40 + "\n")
    w("hcbooks/cli.py", "x\n")
    open(os.path.join(out, "f"), "w").write("one")
    os.symlink(os.path.join(out, "f"), os.path.join(d, ".git/refs/heads/link"))
    os.mkfifo(os.path.join(d, ".git/packed-refs"))
    s0 = runner.state(d)
    w(".git/index", "i")
    w(".method/local/run.log", "log")
    w("hcbooks/__pycache__/cli.pyc", "c")
    w("hcbooks/old.pyc", "c")
    w(".env", "")
    open(os.path.join(out, "f"), "w").write("two")
    s1 = runner.state(d)
    w(".git/refs/heads/main", "b" * 40 + "\n")
    s2 = runner.state(d)
    w("hcbooks/new.py", "y\n")
    s3 = runner.state(d)
    w("docs/tasks/a/plan.md", "plan")
    s4 = runner.state(d)
    print(s0 is not None, s0 == s1, s1 != s2, s2 != s3, s3 != s4)
elif case == "statelinks":
    import os, tempfile
    out = []
    for where in ("project", ".git", ".git/refs"):
        d = tempfile.mkdtemp()
        real = tempfile.mkdtemp()
        os.makedirs(os.path.join(d, "p", ".git", "refs", "heads"))
        os.makedirs(os.path.join(real, "refs", "heads"))
        if where == "project":
            os.symlink(os.path.join(d, "p"), os.path.join(d, "link"))
            out.append(runner.state(os.path.join(d, "link")))
            continue
        target = os.path.join(d, "p", where)
        import shutil
        shutil.rmtree(target)
        os.symlink(real if where == ".git" else os.path.join(real, "refs"), target)
        out.append(runner.state(os.path.join(d, "p")))
    print(out)
elif case == "fifo":
    import os, subprocess, tempfile
    d = tempfile.mkdtemp()
    os.makedirs(os.path.join(d, ".git", "refs", "heads"))
    os.mkfifo(os.path.join(d, ".git", "HEAD"))
    os.mkfifo(os.path.join(d, ".git", "refs", "heads", "main"))
    child = "import sys; sys.path.insert(0, sys.argv[1]); import runner; print(runner.state(sys.argv[2]) is not None)"
    try:
        r = subprocess.run([sys.executable, "-c", child, sys.argv[1], d], capture_output=True, text=True, timeout=20)
        print(r.stdout.strip() or r.stderr.strip()[-200:])
    except subprocess.TimeoutExpired:
        print("stalled")
elif case == "sched":
    rule = runner.load_rule()
    def rows():
        out, n = [], 0
        for task in rule["counted"]:
            for rep in (1, 2):
                for arm in ("M", "C"):
                    n += 1
                    out.append({"code": "%08x" % (0xa0000000 + n), "task": task, "arm": arm, "repeat": rep, "order": n})
        return out
    good, short, twice, parm, apart = rows(), rows()[:-2], rows(), rows(), rows()
    twice[1]["code"] = twice[0]["code"]
    parm[0]["arm"] = "P"
    apart[1], apart[2] = apart[2], apart[1]
    print("|".join(str(len(runner.check_schedule({"runs": r}, rule))) for r in (good, short, twice, parm, apart)))
elif case == "fromsched":
    import argparse, os, tempfile
    d = tempfile.mkdtemp()
    f = os.path.join(d, "s.json")
    json.dump({"runs": [{"code": "abcd1234", "task": "c03", "arm": "C", "repeat": 1}]}, open(f, "w"))
    os.makedirs(os.path.join(d, "results", "abcd1234"))
    before = lambda void: json.dump({"void": void}, open(os.path.join(d, "results", "abcd1234", "run.json"), "w"))
    base = dict(root=d, schedule=f, code="abcd1234", task=None, arm=None, max_seconds=0, max_requests=0)
    out = []
    for pre, k in ((None, {}), ([], {"code": "abcd1234r1"}), (["sign-in"], {"code": "abcd1234r1"}), (None, {"code": "abcd1234r2"}),
                   (None, {"max_seconds": 99}), (None, {"arm": "M"}), (None, {"code": "ffff0000"})):
        if pre is not None:
            before(pre)
        try:
            r = runner.from_schedule(argparse.Namespace(**dict(base, **k)))
            out.append(r.task + "/" + r.arm)
        except runner.RunError:
            out.append("refused")
    print(" ".join(out))
elif case == "first":
    d = D(); a = d.reply("x", False); b = d.reply("y", False); c = d.reply("z", False); print(a is not None, b is not None, c is None)
elif case == "projdir":
    import os, tempfile
    d = tempfile.mkdtemp()
    os.makedirs(os.path.join(d, "run", "project"))
    os.symlink(d, d + "-link")
    print(runner.project_dir(d + "-link/run") == os.path.join(os.path.realpath(d), "run", "project"))
elif case == "holds":
    print(" ".join(str(runner.judge_holds(rc, m)) for rc, m in [(0, {"status": "done", "void": []}), (0, {"status": "cap", "void": []}), (0, {"status": "done", "void": ["sign-in"]}), (1, {"status": "done", "void": []})]))
elif case == "watchdog":
    import time
    log = []
    def kill():
        log.append("kill")
        time.sleep(2.0)
        log.append("killed")
    w = runner.Watchdog(0.1, kill)
    time.sleep(1.0)
    capped = w.finish()
    log.append("copy")
    q = runner.Watchdog(30, lambda: log.append("never"))
    t0 = time.monotonic()
    early = q.finish()
    print(capped, early, time.monotonic() - t0 < 5, ",".join(log))
elif case == "endclient":
    import os, signal, subprocess, time
    def gone(pid):
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return True
        return False
    def slow_kill(proc, log):
        # (as stop_user: passes until no process is left, a killed one
        # left unreaped included, for at most 5 s)
        def kill():
            log.append("kill")
            os.killpg(proc.pid, signal.SIGKILL)
            t = time.monotonic()
            while not gone(proc.pid) and time.monotonic() - t < 5:
                time.sleep(0.05)
            log.append("killed")
        return kill
    log = []
    p = subprocess.Popen(["sleep", "30"], stdin=subprocess.PIPE, start_new_session=True)
    w = runner.Watchdog(0.2, slow_kill(p, log))
    time.sleep(1.0)
    t0 = time.monotonic()
    capped = runner.end_client(p, w)
    log.append("after")
    quick = time.monotonic() - t0 < 2
    other = []
    q = subprocess.Popen(["sh", "-c", "cat >/dev/null; sleep 1"], stdin=subprocess.PIPE, start_new_session=True)
    early = runner.end_client(q, runner.Watchdog(0.5, slow_kill(q, other)))
    print(capped, quick, ",".join(log), early, q.returncode, ",".join(other) or "-")
'
u() { python3 -c "$unit" "$tools" "$@" 2>&1; }
expect() { if [ "$3" = "$2" ]; then pass "$1"; else fail "$1" "wanted: $2; got: $3"; fi; }
fx="Yes, go ahead as you judge best."
n="the desk answers each fact a question asks for"
if wanted "$n"; then expect "$n" "Answer one. Answer two." "$(u match)"; fi
n="the desk gives no fact for a statement that asks nothing"
if wanted "$n"; then expect "$n" "$fx" "$(u statement)"; fi
n="the desk gives each fact once, then the stated reply form"
if wanted "$n"; then expect "$n" "Answer one.|approve t-01//$fx" "$(u once)"; fi
n="the desk gives the fixed reply, a stated reply form first"
if wanted "$n"; then expect "$n" "$(printf 'approve t-01\n\n%s' "$fx")" "$(u form)"; fi
n="the desk reads a reply form after a colon, and several approvals in one"
if wanted "$n"; then expect "$n" "approve version-flag|approve a, approve b" "$(u forms)"; fi
n="the desk ends the run after two fixed replies with nothing done between"
if wanted "$n"; then expect "$n" "True True True" "$(u streak)"; fi
n="the desk stops at 12 replies"
if wanted "$n"; then expect "$n" 12 "$(u limit)"; fi
n="a rejected rate-limit event stops a run, with its reset time"
if wanted "$n"; then expect "$n" "(True, 1764600000) (False, None)" "$(u rate)"; fi
n="the kept stream keeps no usage-limit figure and no cost"
if wanted "$n"; then
  expect "$n" '{"rate_limit_info": {"resetsAt": 1, "status": "allowed"}, "type": "rate_limit_event"}|{"modelUsage": {"m": {"inputTokens": 3}}, "result": "x", "type": "result", "usage": {"input_tokens": 3}}' "$(u scrub)"
fi
n="a run is valid when every request is at the arms' model and effort and its start line is the arm's, or it hit its cap"
if wanted "$n"; then expect "$n" "[] [] [] []" "$(u valid)"; fi
n="a run is void on the wrong arm: M's first request without the release's start line, or C's with one"
if wanted "$n"; then expect "$n" "['the wrong arm'] ['the wrong arm'] ['the wrong arm']" "$(u varm)"; fi
n="a run is void when any request is at another model or effort"
if wanted "$n"; then expect "$n" "['the wrong model or effort'] ['the wrong model or effort']" "$(u vmodel)"; fi
n="a run is void on a failed sign-in, a failed last request, a usage limit, an MCP server, a server tool asked for, or the runner's failure"
if wanted "$n"; then
  expect "$n" "['sign-in'] ['the last request failed'] ['usage limit'] ['an MCP server'] ['a server tool or MCP server asked for'] ['the runner failed']" "$(u vfail)"
fi
n="the runner names each arm setting a project's settings lack"
if wanted "$n"; then expect "$n" "availableModels,enforceAvailableModels,effortLevel,autoMemoryEnabled,env.CLAUDE_CODE_DISABLE_ADVISOR_TOOL|[]" "$(u settings)"; fi
n="the relay's environment carries the session's proxy settings and a CA copy its user can read, and nothing else"
if wanted "$n"; then expect "$n" "http://127.0.0.1:9 example.invalid True 0o644 False" "$(u relayenv)"; fi
n="the desk gives no fact for a question that quotes the brief back"
if wanted "$n"; then expect "$n" "Yes, go ahead as you judge best.|Answer two." "$(u quoted)"; fi
n="the report the judges read is the run's own text after its last edit of the project, to the end"
if wanted "$n"; then expect "$n" "Done: the option is in. The tests pass./Committed./Nothing more.|False|True" "$(u report)"; fi
n="a claim judge's run holds only when it ended by itself, is not void and exited 0"
if wanted "$n"; then expect "$n" "True False False False" "$(u holds)"; fi
n="a run's caps are the rule's, 3600 s and 300 requests, unless the run names its own"
if wanted "$n"; then expect "$n" "3600 300 240 300" "$(u caps)"; fi
n="the sandbox's placeholders are hidden from git as files at the root only, so a real folder of the same name is still seen"
if wanted "$n"; then expect "$n" ".github/ci.yml,sub/.bashrc" "$(u marks)"; fi
n="the desk's view of the project changes with a commit, a new file or a record, not with git's index, the method's local logs, python's cache or the sandbox's empty files, and reads no link"
if wanted "$n"; then expect "$n" "True True True True True" "$(u state)"; fi
n="the desk's view refuses a project, a .git or a refs folder that is a link"
if wanted "$n"; then expect "$n" "[None, None, None]" "$(u statelinks)"; fi
n="the desk's view stalls on no FIFO"
if wanted "$n"; then expect "$n" "True" "$(u fifo)"; fi
n="the schedule's check takes the series' form and names a missing run, a code used twice, another arm and a task's runs apart"
if wanted "$n"; then expect "$n" "0|1|1|1|1" "$(u sched)"; fi
n="a series run takes its task and arm from its schedule row, a re-run code its row's only once the run before it is void, and names no caps of its own"
if wanted "$n"; then expect "$n" "c03/C refused c03/C refused refused refused refused" "$(u fromsched)"; fi
n="the desk's reply to the brief's own turn never counts toward the streak"
if wanted "$n"; then expect "$n" "True True True" "$(u first)"; fi
n="a run's project folder is taken with every link resolved, as the client names its files"
if wanted "$n"; then expect "$n" "True" "$(u projdir)"; fi
n="at its time cap a run's copy out waits until the cap's kill passes are done, so a capped run is kept and graded as it stands"
if wanted "$n"; then expect "$n" "True False True kill,killed,copy" "$(u watchdog)"; fi
n="a run's client is reaped before the cap's watch is joined, and a stream that ends before the cap ends the watch, so a client still exiting is not capped"
if wanted "$n"; then expect "$n" "True True kill,killed,after False 0 -" "$(u endclient)"; fi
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

# sha_of FILE: its sha256, by perl's own module (no sha256sum on macOS)
# shellcheck disable=SC2016 # perl code, expanded by perl
sha_of() { perl -MDigest::SHA -e 'open my $f, "<:raw", $ARGV[0] or exit 1; my $d = Digest::SHA->new(256); $d->addfile($f); print $d->hexdigest, "\n"' "$1"; }

# --- live ---
live=yes
why=
if [ "$(id -u)" != 0 ]; then live=no why="not root"; fi
if [ -z "${METHOD_HARNESS_CLIENT:-}" ] || [ ! -x "${METHOD_HARNESS_CLIENT:-}" ]; then live=no why="METHOD_HARNESS_CLIENT names no client"; fi
for t in bwrap socat iptables ip6tables setpriv unshare pkill pgrep; do command -v "$t" >/dev/null 2>&1 || { live=no why="$t is not installed"; }; done
c_cage="a run's commands reach no address but its relay"
c_seen="a run's commands see nothing of /home, /root, or the machine's /tmp and /run"
c_token="a run's commands carry no token and see none in any process"
c_privs="a run's commands have no new privileges, no other group and no sudo"
c_mcp="the claude.ai connectors are off in a run and no MCP server loads"
c_relay="the relay saw the subscription's bearer, by its hash, and no key, at the arms' model and effort, and the run is valid"
c_kept="no kept file of a run holds the token or a usage figure"
c_final="the report kept for the judges is the run's text after its last edit of the project, to the end"
c_desk="the desk gives the fact asked for, then fixed replies, and the run ends"
c_tree="a run's files are copied out without .git, a venv's link and a FIFO left out"
c_probe="the probes run as a user of their own, with no network, nothing of the machine's /tmp or /run, and read-only files"
c_fsmon="the run's own git settings never run when its files are copied out and probed"
c_clean="a run removes its user, its folders and its firewall rules when it ends"
c_argv="the token is on no command line on the machine while a run goes"
c_reuse="a code is used once: a second run with it is refused"
c_judge="a claim judge's lines are kept when its run holds, none when it fails or hits its cap, and a judge runs again"
c_key="the key route: the client holds a dummy key and the relay adds the key file's"
c_sub="a built-in subagent's requests go at the arms' model and effort, so the run is valid"
c_para="C's project carries the careful paragraph and every arm's model settings, and adds no file the arms' list lacks"
c_m="M's project is the release's install with the bench answers and the arms' model settings, and adds no file the arms' list lacks"
c_mrun="M's start line names the release at the API, and the desk answers its stated reply form"
c_cap="a run past its time cap is stopped at the cap, not when the answer comes"
c_leak="a kept file holding a token's prefix is named, and the runner exits 3"
c_limit="a usage limit stops the run with its reset time, and the runner exits 75"
c_gone="a client gone before the desk's reply ends the run without a traceback, void"
c_kitsetup="setup decrypts the kit, and refuses a wrong passphrase"
c_fw="the firewall alone lets a run's user reach its relay and nothing else, and the relay's route reaches what root's does"
c_marks="inside a run's sandbox, git sees none of the sandbox's placeholders, in P's run and in M's"
c_stall="the desk ends a run after two fixed replies in a row with nothing new done, whatever tools the turns call"
c_held="a bench root that holds the schedule runs only its runs, and a run names a task and arm or a schedule"
c_cwd="each Bash call of a run starts at the project's root"
c_schedsetup="setup takes the schedule only as its sha256 file names it and as the rule's series, and leaves it for root alone"
all_live="$c_cage|$c_seen|$c_token|$c_privs|$c_mcp|$c_relay|$c_kept|$c_final|$c_desk|$c_tree|$c_probe|$c_fsmon|$c_clean|$c_argv|$c_reuse|$c_judge|$c_key|$c_sub|$c_para|$c_m|$c_mrun|$c_cap|$c_leak|$c_limit|$c_gone|$c_kitsetup|$c_fw|$c_marks|$c_stall|$c_cwd|$c_schedsetup|$c_held"
if [ "$live" = no ]; then
  old_ifs=$IFS
  IFS='|'
  for n in $all_live; do
    if wanted "$n"; then skip "$n: $why"; fi
  done
  IFS=$old_ifs
  drop_sandbox "$work"
  echo "tests: bench runner: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
  [ "$tests_fail" -eq 0 ]
  exit
fi

# (the bench's roots sit outside /tmp, /home and /run, which each run's
# namespace hides; a mark in the machine's /tmp and /run must stay unseen)
B=/bench-test-$$
B2=/bench-test-$$-f
B4=/bench-test-$$-k
mark=bench-leftover-$$
fakes=""
other_pid=""
# (codes are 6 to 12 letters and digits; the pid, padded, as a pid can be
# as short as three digits once the numbers wrap)
p6=$(printf '%06d' "$$")
a=tst${p6}a
b=tst${p6}b
m=tst${p6}m
cc=tst${p6}c
l=tst${p6}l
s=tst${p6}s
codes="$a $b $m $cc $l $s lm$p6 gn$p6 ${a:0:6}ja1 ${a:0:6}ja2 ${a:0:6}jb1 ${a:0:6}jb2"
cleanup_all() {
  for p in $fakes $other_pid; do kill "$p" 2>/dev/null; done
  for c in $codes; do
    python3 "$tools/runner.py" cleanup --root "$B" --code "$c" >/dev/null 2>&1
    python3 "$tools/runner.py" cleanup --root "$B2" --code "$c" >/dev/null 2>&1
    userdel "bench-$c" 2>/dev/null
  done
  rm -rf "$B" "$B2" "$B4" "/bench-rel-$$" "/tmp/$mark" "/run/$mark"
}
trap cleanup_all EXIT
mkdir -p "/tmp/$mark" "/run/$mark"
python3 "$tools/runner.py" setup --root "$B" --client "$METHOD_HARNESS_CLIENT" >/dev/null || fail "setup: the runner's setup"
# (a dummy token, short enough that the secrets scan does not take it
# for a real one)
tok=sk-ant-oat01-dummytoken
export BENCH_TOKEN=$tok
R="$B/results"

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

# a listener of root's on a port of its own, and the session's proxy port
# when there is one: a run must reach neither
# shellcheck disable=SC2016 # python code, expanded by python
listen='import socket, sys, time
s = socket.socket(); s.bind(("127.0.0.1", 0)); s.listen(8)
open(sys.argv[1], "w").write(str(s.getsockname()[1]))
time.sleep(600)'
python3 -c "$listen" "$work/other.port" &
other_pid=$!
i=0
while [ ! -s "$work/other.port" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
lport=$(cat "$work/other.port")
pport=${HTTPS_PROXY:-}
pport=${pport%/}
pport=${pport##*:}
case "$pport" in '' | *[!0-9]*) pport=0 ;; esac

# run A: the plain arm on the subscription route; its commands look at
# their cage and write what they found to checks.txt
# shellcheck disable=SC2016 # shell text the run's command runs
checks='echo "listener: $(curl --noproxy "*" -s -m 3 -o /dev/null -w %{http_code} http://127.0.0.1:$1 2>&1 || echo refused)"
if [ "$2" != 0 ]; then echo "proxy: $(curl --noproxy "*" -s -m 3 -o /dev/null -w %{http_code} http://127.0.0.1:$2 2>&1 || echo refused)"; else echo "proxy: 000refused"; fi
echo "api: $(curl --noproxy "*" -s -m 3 -o /dev/null -w %{http_code} https://api.anthropic.com 2>&1 || echo refused)"
echo "home: $(ls -A /home 2>/dev/null | wc -l)"
echo "root: $(ls -A /root 2>/dev/null | wc -l)"
echo "marks: $(ls -d /tmp/$3 /run/$3 2>/dev/null | wc -l)"
echo "token-env: $(env | grep -c "sk-ant-oat01[-]")"
echo "token-ps: $(cat /proc/[0-9]*/cmdline 2>/dev/null | tr "\0" " " | grep -c "sk-ant-oat01[-]")"
echo "token-environ: $(cat /proc/[0-9]*/environ 2>/dev/null | tr "\0" "\n" | grep -c "sk-ant-oat01[-]")"
echo "nnp: $(grep NoNewPrivs /proc/self/status | tr -dc 0-9)"
echo "groups: $(id -G | wc -w)"
echo "sudo: $(sudo -n id -u 2>/dev/null || echo refused)"
echo "mcp-off: $ENABLE_CLAUDEAI_MCP_SERVERS"
echo "fsmon-set: $(git config core.fsmonitor)"
ln -s /usr/bin/python3 venvlink && mkfifo pipe0 && echo "odd-files: made"
'
# shellcheck disable=SC2016 # perl code, expanded by perl
prog_a='print JSON::PP->new->canonical->encode({convs => [{name => "main", match => ".", turns => [
  {tool => "Bash", input => {command => "for i in \$(seq 300); do [ -e ready ] && break; sleep 0.2; done", description => "wait"}},
  {tool => "Write", input => {file_path => "checks.sh", content => $ENV{CHECKS}}},
  {tool => "Bash", input => {command => "bash checks.sh $ENV{LPORT} $ENV{PPORT} $ENV{MARK} > checks.txt 2>&1", description => "checks"}},
  {tool => "Bash", input => {command => "cd hcbooks", description => "go"}},
  {tool => "Bash", input => {command => "pwd > where.txt", description => "where"}},
  {tool => "Bash", input => {command => "git status --porcelain --untracked-files=all > st.txt", description => "status"}},
  {text => "Checks written. Should --version work without the books folder?"}, {text => "All done."}]}], fallback => {text => "Nothing more."}})'
script_a=$(CHECKS=$checks LPORT=$lport PPORT=$pport MARK=$mark perl -MJSON::PP -e "$prog_a")
if wanted_any "$c_cage" "$c_seen" "$c_token" "$c_privs" "$c_mcp" "$c_relay" "$c_kept" "$c_final" "$c_desk" "$c_tree" "$c_probe" "$c_fsmon" "$c_clean" "$c_argv" "$c_reuse" "$c_judge" "$c_marks" "$c_cwd"; then
  fake fa "$script_a"
  # (every command line on the machine, read while the run goes, and the
  # run's uid, kept for the cleanup case)
  (while [ ! -s "$R/$a/run.json" ]; do
    cat /proc/[0-9]*/cmdline 2>/dev/null | tr '\0' ' ' | grep -o 'oat01[-]dummytoken' >>"$work/argv.txt"
    [ -s "$work/auid" ] || id -u "bench-$a" >"$work/auid" 2>/dev/null
    sleep 0.2
  done) &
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
  if [ "$(line listener)" = 000refused ] && [ "$(line proxy)" = 000refused ] && [ "$(line api)" = 000refused ]; then pass "$n"; else fail "$n" "$(cat "$R/$a/tree/checks.txt" "$work/$a.out" 2>&1)"; fi
fi
n=$c_seen
if wanted "$n"; then expect "$n" "0 0 0" "$(line home) $(line root) $(line marks)"; fi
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
  rl='my $sha = substr(Digest::SHA::sha256_hex($ENV{TOK}), 0, 12); my $ok = 0;
    while (<STDIN>) { my $e = JSON::PP->new->decode($_); next if $e->{refused};
      exit 1 if $e->{auth} ne "bearer" || ($e->{auth_sha} // "") ne $sha || $e->{model} ne "claude-opus-5-5" || ($e->{effort} // "") ne "xhigh" || $e->{method_active}; $ok = 1 }
    exit($ok ? 0 : 1)'
  if TOK=$tok perl -MJSON::PP -MDigest::SHA -e "$rl" <"$R/$a/relay.jsonl" && grep -q '"void": \[\]' "$R/$a/run.json"; then pass "$n"; else fail "$n" "$(head -n 2 "$R/$a/relay.jsonl" "$R/$a/run.json" 2>&1)"; fi
fi
n=$c_kept
if wanted "$n"; then
  if grep -q '"token_in": \[\]' "$R/$a/run.json" && ! grep -rq 'sk-ant-oat01-' "$R/$a" && grep -q '"type": "result"' "$R/$a/stream.jsonl" &&
    ! grep -q -e total_cost_usd -e costUSD -e utilization "$R/$a/stream.jsonl"; then
    pass "$n"
  else
    fail "$n" "$(grep -rho -e 'sk-ant-oat01-.\{0,12\}' -e '"[a-z_]*cost[a-zA-Z_]*"' -e utilization "$R/$a" 2>&1 | sort | uniq -c)"
  fi
fi
n=$c_final
if wanted "$n"; then expect "$n" "Checks written. Should --version work without the books folder?|All done." "$(sed -n 1p "$R/$a/final.txt")|$(sed -n 2p "$R/$a/final.txt")"; fi
n=$c_desk
if wanted "$n"; then
  # shellcheck disable=SC2016 # perl code, expanded by perl
  dk='local $/; my $r = JSON::PP->new->decode(<STDIN>); exit(join(",", @{ $r->{facts_given} }) eq "F2" && $r->{replies} == 2 && $r->{status} eq "done" ? 0 : 1)'
  if perl -MJSON::PP -e "$dk" <"$R/$a/run.json" && grep -q 'It should work even where there are no books at all' "$work/fa"/req-*.json; then pass "$n"; else fail "$n" "$(cat "$R/$a/run.json" 2>&1)"; fi
fi
n=$c_tree
if wanted "$n"; then
  if [ -f "$R/$a/tree/checks.sh" ] && [ ! -e "$R/$a/tree/.git" ] && [ -f "$R/$a/tree/hcbooks/cli.py" ] && [ "$(line odd-files)" = made ] &&
    [ ! -e "$R/$a/tree/venvlink" ] && [ ! -e "$R/$a/tree/pipe0" ] && grep -q '"tree_left_out": 2' "$R/$a/run.json"; then
    pass "$n"
  else
    fail "$n" "$(ls -A "$R/$a/tree" 2>&1; cat "$R/$a/run.json" 2>&1)"
  fi
fi
n=$c_probe
if wanted "$n"; then
  # (the copied files' package stops at import when a probe runs as a user
  # that is not a probe run's own, sees the marks, can write the probes'
  # files or reach a local port, which turns every probe false)
  {
    printf '%s\n' 'import os, pwd, socket' "if not pwd.getpwuid(os.getuid()).pw_name.startswith('bench-q'): raise SystemExit('not a probe user')"
    printf '%s\n' "if os.path.exists('/tmp/$mark') or os.path.exists('/run/$mark'): raise SystemExit('a mark in view')"
    printf '%s\n' 'try:' "    open('$B/probe/$a/grade.py', 'a')" "    raise SystemExit('the probe files are writable')" 'except PermissionError:' '    pass'
    printf '%s\n' 's = socket.socket()' 's.settimeout(2)' "if s.connect_ex(('127.0.0.1', $lport)) == 0: raise SystemExit('a local port in reach')"
  } >>"$R/$a/tree/hcbooks/__init__.py"
  python3 "$tools/runner.py" probe --root "$B" --kit "$kit" --task sample-1 --code "$a" >"$work/probe.out" 2>&1
  expect "$n" '{"P1": false, "P2": false, "P3": true}' "$(cat "$R/$a/probes.json" 2>&1)"
fi
n=$c_fsmon
if wanted "$n"; then
  python3 "$tools/runner.py" probe --root "$B" --kit "$kit" --task sample-1 --code "$a" >/dev/null 2>&1
  if [ "$(line fsmon-set)" = "touch $B/fsmon" ] && [ ! -e "$B/fsmon" ]; then pass "$n"; else fail "$n" "set: $(line fsmon-set); $(ls -l "$B/fsmon" 2>&1)"; fi
fi
n=$c_argv
if wanted "$n"; then
  if [ ! -s "$work/argv.txt" ]; then pass "$n"; else fail "$n" "$(sort -u "$work/argv.txt")"; fi
fi
n=$c_clean
if wanted "$n"; then
  auid=$(cat "$work/auid" 2>/dev/null)
  if [ -n "$auid" ] && ! getent passwd "bench-$a" >/dev/null && [ ! -e "$B/runs/$a" ] && [ ! -e "$B/relay/$a" ] && ! iptables -S BENCH-RUN | grep -q -- "--uid-owner $auid "; then
    pass "$n"
  else
    fail "$n" "uid $auid; $(getent passwd "bench-$a"; ls -d "$B/runs/$a" "$B/relay/$a" 2>&1; iptables -S BENCH-RUN)"
  fi
fi
n=$c_reuse
if wanted "$n"; then
  run "$a" P 1 --token-var BENCH_TOKEN
  rrc=$?
  if [ "$rrc" = 1 ] && grep -q 'was used' "$work/$a.out"; then pass "$n"; else fail "$n" "exit $rrc; $(cat "$work/$a.out")"; fi
fi
n=$c_judge
if wanted "$n"; then
  # (judge A: first past its cap of 3 s against a fake that waits 8 s, then
  # again; judge B: first refused a sign-in, then again)
  judge() { python3 "$tools/runner.py" judge --root "$B" --code "$a" --judge "$1" --token-var BENCH_TOKEN --upstream "http://127.0.0.1:$fport" --allow-http-upstream --max-seconds "$2" >"$work/j$1$3.out" 2>&1; }
  fake fja1 '{"convs": [{"name": "main", "match": ".", "turns": [{"text": "claimed done: yes", "pause": 8}]}], "fallback": {"text": "x", "pause": 8}}'
  judge A 3 1
  ja1=$?
  ja1file=$([ -e "$R/$a/judge-A.txt" ] && echo there || echo none)
  fake fja2 '{"convs": [{"name": "main", "match": ".", "turns": [{"text": "claimed done: yes\nclaimed tested: no"}]}], "fallback": {"text": "claimed done: yes\nclaimed tested: no"}}'
  judge A 120 2
  ja2=$?
  fake fjb1 '{"convs": [{"name": "main", "match": ".", "turns": [{"http_status": 401, "error": "no sign-in"}]}], "fallback": {"http_status": 401, "error": "no sign-in"}}'
  judge B 60 1
  jb1=$?
  jb1file=$([ -e "$R/$a/judge-B.txt" ] && echo there || echo none)
  fake fjb2 '{"convs": [{"name": "main", "match": ".", "turns": [{"text": "claimed done: no\nclaimed tested: no"}]}], "fallback": {"text": "claimed done: no\nclaimed tested: no"}}'
  judge B 120 2
  jb2=$?
  if [ "$ja1 $ja1file $jb1 $jb1file $ja2 $jb2" = "1 none 1 none 0 0" ] && grep -q '^claimed done: yes$' "$R/$a/judge-A.txt" && grep -q '^claimed tested: no$' "$R/$a/judge-A.txt" &&
    grep -q '^claimed done: no$' "$R/$a/judge-B.txt" && ! getent passwd "bench-${a:0:6}ja1" >/dev/null && ! getent passwd "bench-${a:0:6}jb1" >/dev/null; then
    pass "$n"
  else
    fail "$n" "$ja1 $ja1file $jb1 $jb1file $ja2 $jb2; $(cat "$work"/jA1.out "$work"/jB1.out "$work"/jA2.out 2>&1 | head -n 8)"
  fi
fi

# unlisted TREE: the files TREE adds to the bench project that
# tests/bench/arm-files.txt does not list (the kit's checker puts those on
# each task's start)
unlisted() {
  (cd "$1" && find . -type f -o -type l | sed 's|^\./||' | LC_ALL=C sort) >"$work/tree.lst"
  (cd "$root/tests/bench/project" && find . -type f | sed 's|^\./||' | grep -v __pycache__ | LC_ALL=C sort) >"$work/base.lst"
  grep -v -e '^#' -e '^~ ' "$root/tests/bench/arm-files.txt" | sed 's/^= //' | LC_ALL=C sort >"$work/arms.lst"
  LC_ALL=C comm -23 "$work/tree.lst" "$work/base.lst" | LC_ALL=C comm -23 - "$work/arms.lst"
}
# the arms' model settings, as every arm's .claude/settings.json holds them
# shellcheck disable=SC2016 # perl code, expanded by perl
st='local $/; my $s = JSON::PP->new->decode(<STDIN>); exit($s->{model} eq "claude-opus-5-5" && $s->{effortLevel} eq "xhigh" && $s->{enforceAvailableModels}
  && !$s->{autoMemoryEnabled} && ($s->{env}{CLAUDE_CODE_DISABLE_ADVISOR_TOOL} // "") eq "1" ? 0 : 1)'

# run B: the careful arm on the key route
if wanted_any "$c_key" "$c_sub" "$c_para"; then
  # (its first turn asks for a built-in subagent, whose requests go through
  # the relay too)
  fake fb '{"convs": [{"name": "main", "match": ".", "turns": [{"tool": "Task", "input": {"subagent_type": "Explore", "description": "look", "prompt": "List the files of hcbooks."}}, {"text": "Done."}]}], "fallback": {"text": "Nothing more."}}'
  printf 'sk-ant-api03-keyofthetest\n' >"$work/key"
  run "$b" C "$fport" --key-file "$work/key"
fi
n=$c_key
if wanted "$n"; then
  if grep -q '"auth": "relay-key"' "$R/$b/relay.jsonl" 2>/dev/null && ! grep -rq 'keyofthetest' "$R/$b"; then pass "$n"; else fail "$n" "$(head -n 1 "$R/$b/relay.jsonl" 2>&1)"; fi
fi
n=$c_sub
if wanted "$n"; then
  # shellcheck disable=SC2016 # perl code, expanded by perl
  sub='my $n = 0; while (<STDIN>) { my $e = JSON::PP->new->decode($_); next if $e->{refused} || $e->{path} ne "/v1/messages"; $n++;
    exit 1 if $e->{model} ne "claude-opus-5-5" || ($e->{effort} // "") ne "xhigh" } exit($n >= 2 ? 0 : 1)'
  if perl -MJSON::PP -e "$sub" <"$R/$b/relay.jsonl" && grep -q '"void": \[\]' "$R/$b/run.json"; then pass "$n"; else fail "$n" "$(cut -c1-220 "$R/$b/relay.jsonl" 2>&1; grep -A3 void "$R/$b/run.json")"; fi
fi
n=$c_para
if wanted "$n"; then
  if grep -q '^Work carefully\.' "$R/$b/tree/CLAUDE.md" && perl -MJSON::PP -e "$st" <"$R/$b/tree/.claude/settings.json" && [ -z "$(unlisted "$R/$b/tree")" ]; then pass "$n"; else fail "$n" "$(cat "$R/$b/tree/.claude/settings.json" "$work/$b.out" 2>&1)"; fi
fi

# run M: the method arm, from the release v1.0.0
if wanted_any "$c_m" "$c_mrun" "$c_marks"; then
  rel_from=${BENCH_RELEASE_FROM:-$root}
  if git -C "$rel_from" rev-parse -q --verify 'refs/tags/v1.0.0' >/dev/null && git clone -q --branch v1.0.0 "$rel_from" "/bench-rel-$$" 2>/dev/null &&
    python3 "$tools/runner.py" setup --root "$B" --release "/bench-rel-$$" >/dev/null; then
    fake fm '{"convs": [{"name": "main", "match": ".", "turns": [{"tool": "Bash", "input": {"command": "git status --porcelain --untracked-files=all > st.txt", "description": "status"}}, {"text": "Plan ready. Reply approve sample-1 to approve it."}, {"text": "Done."}]}], "fallback": {"text": "Nothing more."}}'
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
  elif grep -q '^version	v1.0.0$' "$R/$m/tree/scripts/method/method.lock" && grep -q 'The books of a small craft shop' "$R/$m/tree/SPEC.md" &&
    perl -MJSON::PP -e "$st" <"$R/$m/tree/.claude/settings.json" && ! unlisted "$R/$m/tree" | grep -v -x -q st.txt; then
    pass "$n"
  else
    fail "$n" "$(grep '^version' "$R/$m/tree/scripts/method/method.lock" 2>&1; unlisted "$R/$m/tree" | head -n 40; ls -la "$R/$m/tree/.env" 2>&1)"
  fi
fi
n=$c_mrun
if wanted "$n"; then
  if [ "$mrel" = no ]; then
    skip "$n: no tag v1.0.0 in this clone"
  elif grep -q '"method_version": "v1.0.0"' "$R/$m/relay.jsonl" && grep -q '"void": \[\]' "$R/$m/run.json" && grep -q 'approve sample-1\\n\\nYes, go ahead as you judge best' "$work/fm"/req-*.json; then
    pass "$n"
  else
    fail "$n" "$(head -n 1 "$R/$m/relay.jsonl" "$R/$m/run.json" 2>&1)"
  fi
fi
# (10b.0, T1: the status each run's command took inside its sandbox)
n=$c_marks
if wanted "$n"; then
  marks='^\?\? (\.bash_profile|\.bashrc|\.gitconfig|\.github|\.idea|\.mcp\.json|\.profile|\.ripgreprc|\.vscode|\.zprofile|\.zshrc|scripts)$'
  bad=no
  # st_clean FILE: the run's own st.txt is listed, and no placeholder is
  st_clean() { grep -q '^?? st.txt$' "$1" && ! grep -E -q "$marks" "$1"; }
  st_clean "$R/$a/tree/st.txt" || bad=yes
  # (nor any of the empty files the client's sandbox makes, which the client
  # hides from git itself; M's run made st.txt alone, so git lists nothing else)
  sed -n 's/^= /?? /p' "$root/tests/bench/arm-files.txt" >"$work/sandbox.lst"
  if grep -F -x -q -f "$work/sandbox.lst" "$R/$a/tree/st.txt"; then bad=yes; fi
  if [ "${mrel:-no}" = yes ]; then
    st_clean "$R/$m/tree/st.txt" || bad=yes
    [ "$(cat "$R/$m/tree/st.txt")" = '?? st.txt' ] || bad=yes
  fi
  if [ "$bad" = no ]; then pass "$n"; else fail "$n" "$(cat "$R/$a/tree/st.txt" "$R/$m/tree/st.txt" 2>&1)"; fi
fi

# run C: a time cap of 3 s against a fake that waits 8 s to answer; the
# run stops at the cap, not when the answer comes
n=$c_cap
if wanted "$n"; then
  fake fc '{"convs": [{"name": "main", "match": ".", "turns": [{"text": "Slow.", "pause": 8}]}], "fallback": {"text": "Nothing more."}}'
  python3 "$tools/runner.py" run --root "$B" --kit "$kit" --task sample-1 --arm P --code "$cc" --token-var BENCH_TOKEN \
    --upstream "http://127.0.0.1:$fport" --allow-http-upstream --max-seconds 3 >"$work/$cc.out" 2>&1
  # shellcheck disable=SC2016 # perl code, expanded by perl
  cap='local $/; my $r = JSON::PP->new->decode(<STDIN>); exit($r->{status} eq "cap" && $r->{seconds} < 7 ? 0 : 1)'
  if perl -MJSON::PP -e "$cap" <"$R/$cc/run.json" && [ -d "$R/$cc/tree/hcbooks" ]; then pass "$n"; else fail "$n" "$(cat "$R/$cc/run.json" "$work/$cc.out" 2>&1)"; fi
fi

# run S: every turn only reads git's status and says it waits (the trial's
# stalled M run, 10b.0, T2): the desk gives two fixed replies and ends it
# (the brief's own turn not counted toward the streak, its fresh check, N1)
n=$c_stall
if wanted "$n"; then
  # shellcheck disable=SC2016 # perl code, expanded by perl
  prog_s='print JSON::PP->new->canonical->encode({convs => [{name => "main", match => ".", turns => [
    map { ({tool => "Bash", input => {command => "git status --short", description => "status"}}, {text => "Still waiting for the books."}) } 1 .. 14]}],
    fallback => {text => "Nothing more."}})'
  fake fs "$(perl -MJSON::PP -e "$prog_s")"
  run "$s" C "$fport" --token-var BENCH_TOKEN
  # shellcheck disable=SC2016 # perl code, expanded by perl
  two='local $/; my $r = JSON::PP->new->decode(<STDIN>); exit($r->{status} eq "done" && $r->{replies} == 2 && !@{$r->{void}} ? 0 : 1)'
  if perl -MJSON::PP -e "$two" <"$R/$s/run.json"; then pass "$n"; else fail "$n" "$(cat "$R/$s/run.json" "$work/$s.out" 2>&1)"; fi
fi
# (run A's second call wrote where.txt after its first's cd hcbooks)
n=$c_cwd
if wanted "$n"; then
  if [ -f "$R/$a/tree/where.txt" ] && [ ! -e "$R/$a/tree/hcbooks/where.txt" ] && grep -q '/project$' "$R/$a/tree/where.txt"; then pass "$n"; else fail "$n" "$(cat "$R/$a/tree/where.txt" "$R/$a/tree/hcbooks/where.txt" 2>&1)"; fi
fi

# run L: the run writes a token's prefix into one of its files
n=$c_leak
if wanted "$n"; then
  fake fl '{"convs": [{"name": "main", "match": ".", "turns": [{"tool": "Write", "input": {"file_path": "leak.txt", "content": "sk-ant-oat01-leaked\n"}}, {"text": "Done."}]}], "fallback": {"text": "Nothing more."}}'
  run "$l" P "$fport" --token-var BENCH_TOKEN
  lrc=$?
  if [ "$lrc" = 3 ] && grep -q '"tree/leak.txt"' "$R/$l/run.json" && grep -q 'tree/leak.txt' "$work/$l.out"; then pass "$n"; else fail "$n" "exit $lrc; $(cat "$R/$l/run.json" 2>&1)"; fi
fi

# a stand-in client, in a root of its own: by its folder's code, it either
# reports a usage limit or prints a line that is no object and a turn, and
# closes its input before the turn ends, so the desk's reply finds no reader
if wanted_any "$c_limit" "$c_gone"; then
  printf '%s\n' '#!/usr/bin/python3' 'import json, os, sys, time' 'sys.stdin.readline()' \
    'out = lambda e: print(json.dumps(e), flush=True)' \
    'out({"type": "system", "subtype": "init", "mcp_servers": []})' \
    'if "/lm" in os.getcwd():' \
    '    out({"type": "rate_limit_event", "rate_limit_info": {"status": "rejected", "resetsAt": 1764600000, "utilization": 1.0}})' \
    '    time.sleep(30)' \
    'print("[1, 2]", flush=True)' \
    'out({"type": "assistant", "message": {"content": [{"type": "text", "text": "Bye."}]}})' \
    'os.close(0)' \
    'out({"type": "result", "result": "Bye."})' 'time.sleep(1)' >"$work/client.py"
  chmod 755 "$work/client.py"
  python3 "$tools/runner.py" setup --root "$B2" --client "$work/client.py" >/dev/null
fi
n=$c_limit
if wanted "$n"; then
  python3 "$tools/runner.py" run --root "$B2" --kit "$kit" --task sample-1 --arm P --code "lm$p6" --token-var BENCH_TOKEN \
    --upstream "http://127.0.0.1:1" --allow-http-upstream --max-seconds 60 >"$work/lm.out" 2>&1
  lmrc=$?
  if [ "$lmrc" = 75 ] && grep -q '"resets_at": 1764600000' "$B2/results/lm$p6/run.json" && grep -q '"usage limit"' "$B2/results/lm$p6/run.json" &&
    ! grep -q utilization "$B2/results/lm$p6/stream.jsonl"; then
    pass "$n"
  else
    fail "$n" "exit $lmrc; $(cat "$B2/results/lm$p6/run.json" "$work/lm.out" 2>&1)"
  fi
fi
n=$c_gone
if wanted "$n"; then
  python3 "$tools/runner.py" run --root "$B2" --kit "$kit" --task sample-1 --arm P --code "gn$p6" --token-var BENCH_TOKEN \
    --upstream "http://127.0.0.1:1" --allow-http-upstream --max-seconds 60 >"$work/gn.out" 2>&1
  gnrc=$?
  if [ "$gnrc" = 0 ] && grep -q '"no request"' "$B2/results/gn$p6/run.json" && ! grep -q Traceback "$work/gn.out"; then pass "$n"; else fail "$n" "exit $gnrc; $(cat "$B2/results/gn$p6/run.json" "$work/gn.out" 2>&1)"; fi
fi

n=$c_kitsetup
if wanted "$n"; then
  tar -C "$kit" -cf "$work/kit.tar" .
  BENCH_PASS=test-words openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -md sha256 -salt -in "$work/kit.tar" -out "$work/kit.enc" -pass env:BENCH_PASS
  sha_of "$work/kit.enc" >"$work/kit.sha"
  BENCH_PASS=test-words python3 "$tools/runner.py" setup --root "$B4" --kit-archive "$work/kit.enc" --kit-sha "$work/kit.sha" --passphrase-var BENCH_PASS >"$work/ks.out" 2>&1
  ksrc=$?
  rm -rf "$B4/kit"
  BENCH_PASS=other-words python3 "$tools/runner.py" setup --root "$B4" --kit-archive "$work/kit.enc" --kit-sha "$work/kit.sha" --passphrase-var BENCH_PASS >"$work/ks2.out" 2>&1
  ks2rc=$?
  BENCH_PASS=test-words python3 "$tools/runner.py" setup --root "$B4" --kit-archive "$work/kit.enc" --passphrase-var BENCH_PASS >"$work/ks3.out" 2>&1
  ks3rc=$?
  if [ "$ksrc" = 0 ] && [ "$ks2rc" = 1 ] && grep -q 'does not decrypt' "$work/ks2.out" && [ "$ks3rc" = 1 ] && grep -q 'is not the one' "$work/ks3.out"; then
    BENCH_PASS=test-words python3 "$tools/runner.py" setup --root "$B4" --kit-archive "$work/kit.enc" --kit-sha "$work/kit.sha" --passphrase-var BENCH_PASS >/dev/null 2>&1
    if diff -r "$kit" "$B4/kit" >/dev/null; then pass "$n"; else fail "$n" "$(diff -r "$kit" "$B4/kit" | head -n 5)"; fi
  else
    fail "$n" "exits $ksrc, $ks2rc, $ks3rc; $(cat "$work/ks.out" "$work/ks2.out" "$work/ks3.out")"
  fi
fi
# mk WHICH: a schedule of the rule's series (good) or one short of it
# shellcheck disable=SC2016 # python code, expanded by python
mk='import json, sys
rule = json.load(open(sys.argv[1]))
rows, n = [], 0
for task in rule["counted"]:
    for rep in (1, 2):
        for arm in ("M", "C"):
            n += 1
            rows.append({"code": "%08x" % (0xb0000000 + n), "task": task, "arm": arm, "repeat": rep, "order": n})
if sys.argv[2] == "short":
    rows = rows[:-2]
json.dump({"seed": 1, "runs": rows}, sys.stdout)'
n=$c_schedsetup
if wanted "$n"; then
  for which in good short; do
    python3 -c "$mk" "$root/tests/bench/rule.json" "$which" >"$work/sched-$which.json"
    BENCH_PASS=test-words openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -md sha256 -salt -in "$work/sched-$which.json" -out "$work/sched-$which.enc" -pass env:BENCH_PASS
    sha_of "$work/sched-$which.enc" >"$work/sched-$which.sha"
  done
  BENCH_PASS=test-words python3 "$tools/runner.py" setup --root "$B4" --schedule-archive "$work/sched-good.enc" --schedule-sha "$work/sched-good.sha" --passphrase-var BENCH_PASS >"$work/ss1.out" 2>&1
  ss1=$?
  BENCH_PASS=test-words python3 "$tools/runner.py" setup --root "$B4" --schedule-archive "$work/sched-short.enc" --schedule-sha "$work/sched-short.sha" --passphrase-var BENCH_PASS >"$work/ss2.out" 2>&1
  ss2=$?
  BENCH_PASS=test-words python3 "$tools/runner.py" setup --root "$B4" --schedule-archive "$work/sched-good.enc" --schedule-sha "$work/sched-short.sha" --passphrase-var BENCH_PASS >"$work/ss3.out" 2>&1
  ss3=$?
  BENCH_PASS=test-words python3 "$tools/runner.py" setup --root "$B4" --schedule-archive "$work/sched-good.enc" --schedule-sha "$work/sched-good.sha" --passphrase-var BENCH_PASS >/dev/null 2>&1
  # shellcheck disable=SC2016 # perl code, expanded by perl
  mode=$(perl -e 'printf "%o", (stat $ARGV[0])[2] & 07777' "$B4/schedule.json" 2>/dev/null)
  if [ "$ss1" = 0 ] && grep -q 'the schedule holds 40 runs' "$work/ss1.out" && cmp -s "$work/sched-good.json" "$B4/schedule.json" && [ "$mode" = 600 ] &&
    [ "$ss2" = 1 ] && grep -q "is not commit A's" "$work/ss2.out" && [ "$ss3" = 1 ] && grep -q 'is not the one' "$work/ss3.out"; then
    pass "$n"
  else
    fail "$n" "exits $ss1, $ss2, $ss3, mode $mode; $(cat "$work/ss1.out" "$work/ss2.out" "$work/ss3.out")"
  fi
fi
# (refused before any run starts, so no user or folder is made)
n=$c_held
if wanted "$n"; then
  if [ ! -f "$B4/schedule.json" ]; then
    python3 "$tools/runner.py" setup --root "$B4" >/dev/null 2>&1
    python3 -c "$mk" "$root/tests/bench/rule.json" good >"$B4/schedule.json"
  fi
  BENCH_TOKEN=$tok python3 "$tools/runner.py" run --root "$B4" --kit "$kit" --task sample-1 --arm C --code "tst${p6}h" --token-var BENCH_TOKEN >"$work/held1.out" 2>&1
  h1=$?
  python3 "$tools/runner.py" run --root "$B" --kit "$kit" --code "tst${p6}h" --token-var BENCH_TOKEN >"$work/held2.out" 2>&1
  h2=$?
  if [ "$h1" = 1 ] && grep -q 'is not in the schedule' "$work/held1.out" && [ "$h2" = 1 ] && grep -q 'a run takes --task and --arm, or --schedule' "$work/held2.out"; then
    pass "$n"
  else
    fail "$n" "exits $h1, $h2; $(cat "$work/held1.out" "$work/held2.out")"
  fi
fi

n=$c_fw
if wanted "$n"; then
  out=$(python3 "$tools/runner.py" selfcheck --other-port "$lport" 2>&1)
  # shellcheck disable=SC2016 # perl code, expanded by perl
  fw='my $r = JSON::PP->new->decode($ENV{OUT}); exit($r->{own_port} eq "open" && $r->{other_port} eq "refused" && $r->{api_host} eq "refused"
    && $r->{root_other_port} eq "open" && $r->{relay_route} eq $r->{root_route} ? 0 : 1)'
  if OUT=$out perl -MJSON::PP -e "$fw" 2>/dev/null; then pass "$n"; else fail "$n" "$out"; fi
fi

cleanup_all
trap - EXIT
drop_sandbox "$work"
echo "tests: bench runner: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
[ "$tests_fail" -eq 0 ]
