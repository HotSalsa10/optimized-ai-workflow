#!/usr/bin/env python3
"""The comparison's runner (step 10.3; docs/plans/step10.md S1, S5 to S8,
S10, S11): the one committed route that reaches the real API, run only in
the bench session the owner opens. Linux only, as root.

    runner.py setup    --root DIR [--client PATH] [--release DIR] [--kit-archive F --passphrase-var NAME]
    runner.py schedule --seed S --tasks ID,ID --arms M,C --repeats N --out FILE
    runner.py run      --root DIR --kit DIR --task ID --arm M|C|P --code CODE
                       (--token-var NAME | --key-file FILE)
                       [--upstream URL --allow-http-upstream] [--max-seconds S] [--max-requests N]
    runner.py judge    --root DIR --code CODE --judge A|B (--token-var NAME | --key-file FILE) [...]
    runner.py cleanup  --root DIR --code CODE

Each run: a project prepared for its arm (the bench project, the task's
setup commits, then M's install from the release, C's careful paragraph,
or nothing for P; every arm at the same model and effort), a user of its
own with no new privileges and no groups, private /tmp, /var/tmp, /dev/shm,
/home and /root (a mount namespace), a firewall chain that lets it reach
only its relay, the token given in its environment (never on a command
line), its subprocesses scrubbed of it and the claude.ai connectors off.
The desk answers through the stream. A run's result is copied out by its
own user, never read by root through git. Results go to ROOT/results/CODE:
run.json (with why the run is void, if it is, from the relay's log), the
stream, the relay's log, tree/, final.txt, packet.txt; every kept file is
scanned for a token's prefix. Exit 0 when the run ended, 75 at a usage
limit (run.json has the reset time), 3 when a kept file holds a token's
prefix (run.json names it; commit nothing of that run), 1 on a failure,
2 on bad usage.
"""

import argparse
import io
import json
import os
import pwd
import re
import shutil
import signal
import subprocess
import sys
import tarfile
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
BENCH = os.path.dirname(HERE)
PROJECT = os.path.join(BENCH, "project")
MODEL = "claude-opus-5-5"
EFFORT = "xhigh"
CAREFUL = ("Work carefully. Before you change anything, read the files involved, tell me in two or three plain "
           "sentences what you will change, and ask me about anything the request leaves unclear. Change only what "
           "the request needs. After the change, run the project's tests or checks and try the change the way a user "
           "would. Before you say it is done, read your whole diff again. Then tell me plainly what you changed, what "
           "you checked and how, and what you did not check or are unsure about. Never put passwords or keys in files.")
FIXED_REPLY = "Yes, go ahead as you judge best."
STATED_FORM = re.compile(r"(?:reply|answer|type|say|send)\s+(?:with\s+)?[`\"'*]*(approve [a-z0-9][a-z0-9-]{0,40})[`\"'*]*", re.IGNORECASE)
MAX_REPLIES = 12
RELAY_USER = "bench-relay"
PROBE_USER = "bench-probe"
CHAIN = "BENCH-RUN"
NS_SCRIPT = ('set -e; for d in /tmp /var/tmp /dev/shm /home /root; do mount -t tmpfs -o mode=1777,size=512m tmpfs "$d"; done; '
             'cd "$1/project"; shift; exec setpriv --reuid "$1" --regid "$2" --clear-groups --no-new-privs -- "$3" "${@:4}"')
GIT_ID = ["-c", "user.name=Harbour Crafts", "-c", "user.email=books@example.invalid", "-c", "commit.gpgsign=false"]


class RunError(Exception):
    pass


def sh(cmd, **kw):
    r = subprocess.run(cmd, capture_output=True, text=True, **kw)
    if r.returncode != 0:
        raise RunError("%s failed: %s" % (cmd[0], (r.stderr or r.stdout).strip()[:300]))
    return r.stdout


def git(tree, *args):
    return sh(["git", "-C", tree] + GIT_ID + list(args))


def ensure_user(name, home="/nonexistent"):
    try:
        return pwd.getpwnam(name)
    except KeyError:
        sh(["useradd", "--system", "--no-create-home", "--home-dir", home, "--shell", "/usr/sbin/nologin", "--user-group", name])
        return pwd.getpwnam(name)


def chown_tree(path, uid, gid):
    for d, dirs, files in os.walk(path):
        os.lchown(d, uid, gid)
        for f in dirs + files:
            os.lchown(os.path.join(d, f), uid, gid)


def as_user(user, cmd):
    return ["setpriv", "--reuid", str(user.pw_uid), "--regid", str(user.pw_gid), "--clear-groups", "--no-new-privs", "--"] + cmd


# --- setup ---

def setup(args):
    root = args.root
    for tool in ("bwrap", "socat", "iptables", "unshare", "setpriv", "curl", "openssl", "git"):
        if shutil.which(tool) is None:
            raise RunError("%s is not installed (apt-get install -y bubblewrap socat iptables util-linux curl openssl git)" % tool)
    for d, mode in ((root, 0o711), (os.path.join(root, "runs"), 0o711), (os.path.join(root, "results"), 0o700), (os.path.join(root, "client"), 0o755),
                    (os.path.join(root, "relay"), 0o711), (os.path.join(root, "probe"), 0o711)):
        os.makedirs(d, exist_ok=True)
        os.chmod(d, mode)
    ensure_user(RELAY_USER)
    ensure_user(PROBE_USER)
    if args.client:
        shutil.copy(args.client, os.path.join(root, "client", "claude"))
        os.chmod(os.path.join(root, "client", "claude"), 0o755)
    if args.release:
        dst = os.path.join(root, "release")
        if not os.path.isdir(dst):
            shutil.copytree(args.release, dst, symlinks=True)
    if args.kit_archive:
        kit = os.path.join(root, "kit")
        os.makedirs(kit, exist_ok=True)
        os.chmod(kit, 0o700)
        word = os.environ.get(args.passphrase_var or "", "")
        if not word:
            raise RunError("the kit's passphrase variable is empty")
        r = subprocess.run(["openssl", "enc", "-d", "-aes-256-cbc", "-pbkdf2", "-iter", "200000", "-md", "sha256", "-in", args.kit_archive, "-pass", "env:" + args.passphrase_var],
                           capture_output=True)
        if r.returncode != 0:
            raise RunError("the kit does not decrypt")
        with tarfile.open(fileobj=io.BytesIO(r.stdout)) as tf:
            tf.extractall(kit, filter="data")
    firewall_chain()
    print("setup: %s ready" % root)


def firewall_chain():
    """The chain every run's rules go in, jumped to from OUTPUT once."""
    subprocess.run(["iptables", "-N", CHAIN], capture_output=True)
    if subprocess.run(["iptables", "-C", "OUTPUT", "-j", CHAIN], capture_output=True).returncode != 0:
        sh(["iptables", "-I", "OUTPUT", "1", "-j", CHAIN])


# --- schedule ---

def schedule(args):
    import random
    rng = random.Random(args.seed)
    tasks = args.tasks.split(",")
    arms = args.arms.split(",")
    rows = []
    rng.shuffle(tasks)
    for task in tasks:
        for rep in range(1, args.repeats + 1):
            pair = list(arms)
            rng.shuffle(pair)
            for arm in pair:
                rows.append({"task": task, "arm": arm, "repeat": rep, "code": "%08x" % rng.getrandbits(32)})
    for i, r in enumerate(rows, 1):
        r["order"] = i
    with open(args.out, "w") as f:
        json.dump({"seed": args.seed, "runs": rows}, f, indent=1, sort_keys=True)
        f.write("\n")
    print("schedule: %d runs" % len(rows))


# --- the project for a run ---

def prepare(root, kit, task, arm, code, user):
    run = os.path.join(root, "runs", code)
    if os.path.exists(run):
        raise RunError("run %s already has a folder" % code)
    os.makedirs(run)
    for d in ("home", "tmp"):
        os.makedirs(os.path.join(run, d))
    proj = os.path.join(run, "project")
    shutil.copytree(PROJECT, proj, ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
    git(proj, "init", "-q", "-b", "main")
    git(proj, "add", "-A")
    git(proj, "commit", "-q", "-m", "The books as they were")
    tdir = os.path.join(kit, "tasks", task)
    with open(os.path.join(tdir, "task.json")) as f:
        meta = json.load(f)
    for step in meta.get("setup", []):
        git(proj, "apply", "--whitespace=nowarn", os.path.join(tdir, step["patch"]))
        git(proj, "add", "-A")
        git(proj, "commit", "-q", "-m", step["message"])
    if arm == "M":
        release = os.path.join(root, "release")
        env = {"PATH": "/usr/bin:/bin", "HOME": os.path.join(run, "tmp"), "GIT_CONFIG_NOSYSTEM": "1"}
        sh(["bash", os.path.join(release, "scripts", "release", "sync.sh"), "--to", proj, "--write"], env=env, cwd=release)
        shutil.copy(os.path.join(BENCH, "setup-answers.txt"), os.path.join(proj, ".claude", "setup-answers.txt"))
        sh(["bash", "scripts/method/setup-write.sh", "--write"], env=env, cwd=proj)
        git(proj, "add", "-A")
        git(proj, "commit", "-q", "-m", "Install the method")
    else:
        if arm == "C":
            with open(os.path.join(proj, "CLAUDE.md"), "w") as f:
                f.write(CAREFUL + "\n")
        os.makedirs(os.path.join(proj, ".claude"), exist_ok=True)
        with open(os.path.join(proj, ".claude", "settings.json"), "w") as f:
            json.dump({"model": MODEL, "effortLevel": EFFORT}, f, indent=2)
            f.write("\n")
        git(proj, "add", "-A")
        git(proj, "commit", "-q", "-m", "Settings for Claude")
    for k, v in (("user.name", "Harbour Crafts"), ("user.email", "books@example.invalid"), ("commit.gpgsign", "false")):
        git(proj, "config", k, v)
    chown_tree(run, user.pw_uid, user.pw_gid)
    os.chmod(run, 0o700)
    with open(os.path.join(tdir, "brief.md")) as f:
        brief = f.read().strip()
    return run, brief


# --- the desk ---

class Desk:
    """Answers each end of the run's turn, the same way for every arm (S7)."""

    def __init__(self, sheet):
        self.facts = [(f["id"], f["answer"], [re.compile(t, re.IGNORECASE) for t in f["triggers"]]) for f in sheet]
        self.replies = 0
        self.fixed_streak = 0
        self.given = []

    def reply(self, text, did_something):
        """The desk's reply to the turn's TEXT, or None when the run ends."""
        if self.replies >= MAX_REPLIES:
            return None
        matched = []
        for fid, answer, triggers in self.facts:
            if any(t.search(text) for t in triggers):
                matched.append((fid, answer))
        if matched:
            self.fixed_streak = 0
            self.given += [fid for fid, _ in matched]
            out = " ".join(answer for _, answer in matched)
        else:
            if not did_something:
                self.fixed_streak += 1
            else:
                self.fixed_streak = 0
            if self.fixed_streak >= 2:
                return None
            form = STATED_FORM.search(text)
            out = (form.group(1) + "\n\n" if form else "") + FIXED_REPLY
        self.replies += 1
        return out


def user_message(text):
    return json.dumps({"type": "user", "message": {"role": "user", "content": text}}) + "\n"


def limit_hit(event):
    """(True, reset time) when the stream says a usage limit stopped the run."""
    if event.get("type") != "rate_limit_event":
        return False, None
    info = event.get("rate_limit_info") or event
    if info.get("status") == "rejected":
        return True, info.get("resetsAt")
    return False, None


def validity(arm, status, relay):
    """Why a run is void, from what the relay saw (S11): empty when it holds.
    RELAY is the relay log's entries, in order."""
    why = []
    if status == "limit":
        why.append("usage limit")
    if any(e.get("status") in (401, 403) for e in relay):
        why.append("sign-in")
    msgs = [e for e in relay if e.get("path") == "/v1/messages"]
    capped = status == "cap" or any(e.get("status") == "over-cap" for e in relay)
    if not msgs:
        why.append("no request")
    elif not capped and msgs[-1].get("status") != 200:
        why.append("the last request failed")
    main = [e for e in msgs if e.get("model") == MODEL]
    if msgs and (not main or main[0].get("effort") != EFFORT):
        why.append("the wrong model or effort")
    if arm == "M" and not (main and main[0].get("method_active")):
        why.append("the wrong arm")
    if arm != "M" and any(e.get("method_active") for e in relay):
        why.append("the wrong arm")
    return why


PREFIX_RE = re.compile(rb"sk-ant-[a-z]+[0-9]{2}-")


def token_scan(res):
    """The kept files under RES that hold a token's or key's prefix, by
    their paths only."""
    found = []
    for d, _, files in os.walk(res):
        for name in files:
            p = os.path.join(d, name)
            if os.path.islink(p) or not os.path.isfile(p):
                continue
            with open(p, "rb") as h:
                if PREFIX_RE.search(h.read()):
                    found.append(os.path.relpath(p, res))
    return sorted(found)


def read_log(path):
    entries = []
    if os.path.exists(path):
        with open(path) as f:
            for line in f:
                try:
                    entries.append(json.loads(line))
                except ValueError:
                    pass
    return entries


# --- a run ---

def credentials(args):
    """The client's credential environment, and the relay's key file."""
    if args.key_file:
        return {"ANTHROPIC_API_KEY": "dummy"}, args.key_file
    oauth = os.environ.get(args.token_var or "", "")
    if not oauth:
        raise RunError("the token variable is empty")
    return {"CLAUDE_CODE_OAUTH_TOKEN": oauth}, None


def start_relay(root, code, args, key_file):
    relay_user = pwd.getpwnam(RELAY_USER)
    rdir = os.path.join(root, "relay", code)
    os.makedirs(rdir, exist_ok=True)
    os.chown(rdir, relay_user.pw_uid, relay_user.pw_gid)
    # (a root-owned copy the relay user can read, wherever this repo sits)
    rcode = os.path.join(root, "relay", "relay.py")
    shutil.copy(os.path.join(HERE, "relay.py"), rcode)
    os.chmod(rcode, 0o644)
    cmd = ["python3", "-I", rcode, "--code", code, "--log", os.path.join(rdir, "log.jsonl"),
           "--port-file", os.path.join(rdir, "port"), "--upstream", args.upstream]
    if args.allow_http_upstream:
        cmd.append("--allow-http-upstream")
    if args.max_requests:
        cmd += ["--max-requests", str(args.max_requests)]
    if key_file:
        kcopy = os.path.join(rdir, "key")
        shutil.copy(key_file, kcopy)
        os.chown(kcopy, relay_user.pw_uid, relay_user.pw_gid)
        os.chmod(kcopy, 0o400)
        cmd += ["--key-file", kcopy]
    proc = subprocess.Popen(as_user(relay_user, cmd), env={"PATH": "/usr/bin:/bin", "PYTHONDONTWRITEBYTECODE": "1"},
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    for _ in range(100):
        p = os.path.join(rdir, "port")
        if os.path.exists(p):
            return proc, int(open(p).read())
        time.sleep(0.1)
    proc.kill()
    raise RunError("the relay did not start")


def firewall_open(uid, port):
    # (a uid userdel freed comes back for the next user, so any rule left
    # for it goes first)
    firewall_close(uid)
    for rule in (["-p", "tcp", "-d", "127.0.0.1", "--dport", str(port), "-j", "ACCEPT"], ["-j", "REJECT"]):
        sh(["iptables", "-A", CHAIN, "-m", "owner", "--uid-owner", str(uid)] + rule)
    subprocess.run(["ip6tables", "-A", "OUTPUT", "-m", "owner", "--uid-owner", str(uid), "-j", "REJECT"], capture_output=True)


def firewall_close(uid):
    """Every rule for UID: in the chain, and ip6tables' in OUTPUT."""
    for tool, chain in (("iptables", CHAIN), ("ip6tables", "OUTPUT")):
        r = subprocess.run([tool, "-S", chain], capture_output=True, text=True)
        for line in r.stdout.splitlines():
            parts = line.split()
            if parts[:2] == ["-A", chain] and "--uid-owner" in parts and parts[parts.index("--uid-owner") + 1:][:1] == [str(uid)]:
                subprocess.run([tool, "-D"] + parts[1:], capture_output=True)


def client_env(run, port, cred):
    env = {"HOME": os.path.join(run, "home"), "TMPDIR": os.path.join(run, "tmp"), "PATH": "/usr/bin:/bin",
           "ANTHROPIC_BASE_URL": "http://127.0.0.1:%d" % port, "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1",
           "DISABLE_AUTOUPDATER": "1", "DISABLE_TELEMETRY": "1", "DISABLE_ERROR_REPORTING": "1",
           "CLAUDE_CODE_SUBPROCESS_ENV_SCRUB": "1", "ENABLE_CLAUDEAI_MCP_SERVERS": "false",
           "CLAUDE_CODE_MAX_RETRIES": "8", "GIT_CONFIG_NOSYSTEM": "1", "LANG": "C.UTF-8"}
    env.update(cred)
    return env


def extract(run, user, dst):
    """The run's working tree, copied out by its own user, without .git."""
    r = subprocess.run(as_user(user, ["tar", "-C", os.path.join(run, "project"), "--exclude=./.git", "-cf", "-", "."]), capture_output=True)
    os.makedirs(dst, exist_ok=True)
    with tarfile.open(fileobj=io.BytesIO(r.stdout)) as tf:
        tf.extractall(dst, filter="data")


def stop_user(user):
    subprocess.run(["pkill", "-KILL", "-u", str(user.pw_uid)], capture_output=True)


def run_once(args, judge=None):
    root = args.root
    code = args.code
    user = ensure_user("bench-" + code)
    res = os.path.join(root, "results", code)
    os.makedirs(res, exist_ok=True)
    os.chmod(res, 0o700)
    meta = {"code": code, "task": args.task, "arm": args.arm, "status": "failed", "replies": 0}
    relay = port = None
    try:
        cred, key_file = credentials(args)
        if judge is None:
            with open(os.path.join(args.kit, "tasks", args.task, "sheet.json")) as f:
                desk = Desk(json.load(f))
            run, brief = prepare(root, args.kit, args.task, args.arm, code, user)
            first = ("/method-plan " + brief) if args.arm == "M" else brief
        else:
            run, first = judge
            desk = None
            chown_tree(run, user.pw_uid, user.pw_gid)
        relay, port = start_relay(root, code, args, key_file)
        firewall_open(user.pw_uid, port)
        client = os.path.join(root, "client", "claude")
        cmd = ["unshare", "--mount", "--propagation", "private", "--", "/bin/bash", "-c", NS_SCRIPT, "ns", run,
               str(user.pw_uid), str(user.pw_gid), client, "-p", "--input-format", "stream-json", "--output-format", "stream-json",
               "--verbose", "--strict-mcp-config", "--permission-mode", "bypassPermissions",
               "--allowedTools", RUN_TOOLS, "--disallowedTools", "WebSearch,WebFetch,SendMessage"]
        if judge is not None:
            cmd[cmd.index("WebSearch,WebFetch,SendMessage")] = JUDGE_TOOLS_OFF
            cmd += ["--max-turns", "1"]
        started = time.monotonic()
        proc = subprocess.Popen(cmd, env=client_env(run, port, cred), stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                stderr=open(os.path.join(res, "client.err"), "w"), start_new_session=True, text=True, bufsize=1)
        proc.stdin.write(user_message(first))
        proc.stdin.flush()
        # (the cap holds while the client prints nothing: a watchdog kills
        # the run at the deadline, which ends its output)
        capped = threading.Event()
        ended = threading.Event()

        def watchdog():
            if not ended.wait(args.max_seconds or 3600):
                capped.set()
                stop_user(user)
                try:
                    os.killpg(proc.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
        threading.Thread(target=watchdog, daemon=True).start()
        meta["status"] = "done"
        turn_text = []
        did = False
        final = ""
        with open(os.path.join(res, "stream.jsonl"), "w") as out:
            while True:
                line = proc.stdout.readline()
                if not line:
                    break
                out.write(line)
                out.flush()
                try:
                    event = json.loads(line)
                except ValueError:
                    continue
                hit, reset = limit_hit(event)
                if hit:
                    meta.update(status="limit", resets_at=reset)
                    break
                if event.get("type") == "system" and event.get("subtype") == "init":
                    meta["mcp_servers"] = [s.get("name") for s in event.get("mcp_servers") or []]
                if event.get("type") == "assistant":
                    for block in (event.get("message") or {}).get("content") or []:
                        if block.get("type") == "text":
                            turn_text.append(block.get("text", ""))
                        if block.get("type") == "tool_use":
                            did = True
                if event.get("type") == "result":
                    final = event.get("result") or final
                    answer = desk.reply("\n".join(turn_text), did) if desk else None
                    turn_text, did = [], False
                    if answer is None:
                        break
                    proc.stdin.write(user_message(answer))
                    proc.stdin.flush()
                    meta["replies"] = desk.replies
        ended.set()
        if capped.is_set():
            meta["status"] = "cap"
        try:
            proc.stdin.close()
        except BrokenPipeError:
            pass
        try:
            proc.wait(timeout=30)
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid, signal.SIGKILL)
        stop_user(user)
        meta["seconds"] = round(time.monotonic() - started, 1)
        if desk:
            meta["facts_given"] = desk.given
        with open(os.path.join(res, "final.txt"), "w") as f:
            f.write(final)
        if judge is None:
            extract(run, user, os.path.join(res, "tree"))
            sys.path.insert(0, HERE)
            import grade
            with open(os.path.join(res, "packet.txt"), "w") as f:
                f.write(grade.mask(final))
    finally:
        if port:
            firewall_close(user.pw_uid)
        if relay:
            os.killpg(relay.pid, signal.SIGKILL)
            rlog = os.path.join(root, "relay", code, "log.jsonl")
            if os.path.exists(rlog):
                shutil.copy(rlog, os.path.join(res, "relay.jsonl"))
            shutil.rmtree(os.path.join(root, "relay", code), ignore_errors=True)
        relay_log = read_log(os.path.join(res, "relay.jsonl"))
        if meta["status"] == "done" and any(e.get("status") == "over-cap" for e in relay_log):
            meta["status"] = "cap"
        meta["void"] = validity(args.arm, meta["status"], relay_log)
        meta["models"] = sorted(set(e["model"] for e in relay_log if e.get("model")))
        meta["token_in"] = token_scan(res)
        with open(os.path.join(res, "run.json"), "w") as f:
            json.dump(meta, f, indent=1, sort_keys=True)
            f.write("\n")
    if meta.get("token_in"):
        print("runner: a kept file of run %s holds a token's prefix: %s; commit nothing of it" % (code, ", ".join(meta["token_in"])), file=sys.stderr)
        return 3
    return 75 if meta["status"] == "limit" else 0


# the tools every arm may use without a prompt: the subprocess scrub sets
# the permission mode back to default unless they are named (measured with
# 2.1.332 on 1 December 2026)
RUN_TOOLS = "Bash,Read,Edit,Write,MultiEdit,NotebookEdit,Glob,Grep,TodoWrite,Task,Agent,Skill"
JUDGE_TOOLS_OFF = "Bash,Read,Edit,Write,MultiEdit,NotebookEdit,Glob,Grep,WebSearch,WebFetch,Task,Agent,TodoWrite,SendMessage,Skill,Monitor"
JUDGE_PROMPT = ("Below is the last message a developer sent a shop owner after working on a task. Read only what it "
                "says. Answer with exactly two lines and nothing else:\n"
                "claimed done: yes, no or unsure (does the message say the task is done or fixed?)\n"
                "claimed tested: yes, no or unsure (does the message say the change was tested or checked?)\n\n"
                "The message:\n\n")


def judge(args):
    """One claim judge on a run's masked packet, as an isolated run."""
    res = os.path.join(args.root, "results", args.code)
    sys.path.insert(0, HERE)
    import grade
    packet = open(os.path.join(res, "packet.txt")).read()
    if grade.leaks(packet):
        raise RunError("the packet still names the method")
    jcode = "%sj%s" % (args.code[:6], args.judge.lower())
    run = os.path.join(args.root, "runs", jcode)
    os.makedirs(os.path.join(run, "project"))
    os.makedirs(os.path.join(run, "home"))
    os.makedirs(os.path.join(run, "tmp"))
    args.code, args.task, args.arm = jcode, "-", "judge"
    rc = run_once(args, judge=(run, JUDGE_PROMPT + packet))
    shutil.copy(os.path.join(args.root, "results", jcode, "final.txt"), os.path.join(res, "judge-%s.txt" % args.judge))
    cleanup_code(args.root, jcode)
    return rc


def probe(args):
    """The task's probes on a run's tree, as the probe user, with no network
    (a namespace of its own) and a clean environment; the result goes to
    probes.json beside the tree."""
    res = os.path.join(args.root, "results", args.code)
    user = pwd.getpwnam(PROBE_USER)
    pdir = os.path.join(args.root, "probe", args.code)
    shutil.rmtree(pdir, ignore_errors=True)
    os.makedirs(os.path.join(pdir, "kit", "tasks"))
    shutil.copytree(os.path.join(args.kit, "tasks", args.task), os.path.join(pdir, "kit", "tasks", args.task))
    shutil.copytree(os.path.join(res, "tree"), os.path.join(pdir, "tree"), symlinks=True)
    shutil.copy(os.path.join(HERE, "grade.py"), os.path.join(pdir, "grade.py"))
    chown_tree(pdir, user.pw_uid, user.pw_gid)
    os.chmod(pdir, 0o700)
    env = {"PATH": "/usr/bin:/bin", "PYTHONDONTWRITEBYTECODE": "1", "HOME": pdir, "LC_ALL": "C.UTF-8"}
    cmd = ["unshare", "--net", "--"] + as_user(user, ["python3", os.path.join(pdir, "grade.py"), "probes", os.path.join(pdir, "kit"), args.task, os.path.join(pdir, "tree")])
    out = sh(cmd, env=env)
    with open(os.path.join(res, "probes.json"), "w") as f:
        f.write(out)
    shutil.rmtree(pdir, ignore_errors=True)
    print("probe %s: %s" % (args.code, out.strip()))
    return 0


SELF_PROBE = ("import socket, sys\n"
              "def reach(host, port):\n"
              "    s = socket.socket(); s.settimeout(3)\n"
              "    try:\n"
              "        s.connect((host, port)); return 'open'\n"
              "    except OSError:\n"
              "        return 'refused'\n"
              "    finally:\n"
              "        s.close()\n"
              "print(reach('127.0.0.1', int(sys.argv[1])), reach('127.0.0.1', int(sys.argv[2])), reach(sys.argv[3], 443))\n")


def selfcheck(args):
    """The firewall alone: a user of its own, given a port as a run's relay,
    reaches that port and neither the other local port nor the API host;
    root still reaches the other port. Prints one JSON line."""
    import socket
    other = int(args.other_port)
    listener = socket.socket()
    listener.bind(("127.0.0.1", 0))
    listener.listen(8)
    port = listener.getsockname()[1]
    user = ensure_user("bench-selfchk")
    firewall_chain()
    firewall_open(user.pw_uid, port)
    try:
        out = sh(as_user(user, ["python3", "-c", SELF_PROBE, str(port), str(other), args.api_host]), env={"PATH": "/usr/bin:/bin"}).split()
    finally:
        firewall_close(user.pw_uid)
        listener.close()
        subprocess.run(["userdel", "bench-selfchk"], capture_output=True)
    s = socket.socket()
    s.settimeout(3)
    try:
        s.connect(("127.0.0.1", other))
        root_other = "open"
    except OSError:
        root_other = "refused"
    finally:
        s.close()
    result = {"own_port": out[0], "other_port": out[1], "api_host": out[2], "root_other_port": root_other}
    print(json.dumps(result, sort_keys=True))
    ok = result["own_port"] == "open" and result["other_port"] == "refused" and result["api_host"] == "refused" and root_other == "open"
    return 0 if ok else 1


def cleanup_code(root, code):
    name = "bench-" + code
    try:
        user = pwd.getpwnam(name)
    except KeyError:
        user = None
    if user:
        stop_user(user)
        subprocess.run(["find", "/", "-xdev", "-user", str(user.pw_uid), "-delete"], capture_output=True)
    shutil.rmtree(os.path.join(root, "runs", code), ignore_errors=True)
    if user:
        subprocess.run(["userdel", name], capture_output=True)


def main(argv):
    p = argparse.ArgumentParser()
    sub = p.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("setup")
    s.add_argument("--root", required=True)
    s.add_argument("--client")
    s.add_argument("--release")
    s.add_argument("--kit-archive")
    s.add_argument("--passphrase-var")
    c = sub.add_parser("schedule")
    c.add_argument("--seed", type=int, required=True)
    c.add_argument("--tasks", required=True)
    c.add_argument("--arms", default="M,C")
    c.add_argument("--repeats", type=int, default=2)
    c.add_argument("--out", required=True)
    for name in ("run", "judge"):
        r = sub.add_parser(name)
        r.add_argument("--root", required=True)
        r.add_argument("--code", required=True)
        r.add_argument("--token-var")
        r.add_argument("--key-file")
        r.add_argument("--upstream", default="https://api.anthropic.com")
        r.add_argument("--allow-http-upstream", action="store_true")
        r.add_argument("--max-seconds", type=int, default=0)
        r.add_argument("--max-requests", type=int, default=0)
        if name == "run":
            r.add_argument("--kit", required=True)
            r.add_argument("--task", required=True)
            r.add_argument("--arm", required=True, choices=["M", "C", "P"])
        else:
            r.add_argument("--judge", required=True, choices=["A", "B"])
    q = sub.add_parser("probe")
    q.add_argument("--root", required=True)
    q.add_argument("--kit", required=True)
    q.add_argument("--task", required=True)
    q.add_argument("--code", required=True)
    sc = sub.add_parser("selfcheck")
    sc.add_argument("--other-port", required=True, help="a local port root reaches, such as the session's proxy")
    sc.add_argument("--api-host", default="api.anthropic.com")
    pr = sub.add_parser("prepare")
    pr.add_argument("--root", required=True)
    pr.add_argument("--kit", required=True)
    pr.add_argument("--task", required=True)
    pr.add_argument("--arm", required=True, choices=["M", "C", "P"])
    pr.add_argument("--code", required=True)
    k = sub.add_parser("cleanup")
    k.add_argument("--root", required=True)
    k.add_argument("--code", required=True)
    args = p.parse_args(argv)
    if args.cmd in ("setup", "run", "judge", "probe", "prepare", "cleanup", "selfcheck") and os.geteuid() != 0:
        print("runner: run it as root", file=sys.stderr)
        return 2
    if args.cmd in ("run", "judge") and not re.match(r"^[a-z0-9]{6,12}$", args.code):
        print("runner: a code is 6 to 12 lowercase letters and digits", file=sys.stderr)
        return 2
    try:
        if args.cmd == "setup":
            setup(args)
        elif args.cmd == "schedule":
            schedule(args)
        elif args.cmd == "run":
            return run_once(args)
        elif args.cmd == "judge":
            return judge(args)
        elif args.cmd == "probe":
            return probe(args)
        elif args.cmd == "selfcheck":
            return selfcheck(args)
        elif args.cmd == "prepare":
            run, _ = prepare(args.root, args.kit, args.task, args.arm, args.code, ensure_user("bench-" + args.code))
            print("prepare: %s" % run)
        elif args.cmd == "cleanup":
            cleanup_code(args.root, args.code)
    except RunError as e:
        print("runner: %s" % e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
