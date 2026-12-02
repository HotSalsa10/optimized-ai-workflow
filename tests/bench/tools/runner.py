#!/usr/bin/env python3
"""The comparison's runner (step 10.3; docs/plans/step10.md S1, S5 to S8,
S10, S11). It reaches the real API only in the bench session the owner
opens; its tests run it as root against the harness's fake API in any
session (A85 (5), (9)). Linux only, as root.

    runner.py setup     --root DIR [--client PATH] [--release DIR] [--kit-archive F --passphrase-var NAME]
    runner.py schedule  --seed S --tasks ID,ID --arms M,C --repeats N --out FILE
    runner.py run       --root DIR --kit DIR --task ID --arm M|C|P --code CODE
                        (--token-var NAME | --key-file FILE)
                        [--upstream URL --allow-http-upstream] [--max-seconds S] [--max-requests N]
                        (the caps default to tests/bench/rule.json's)
    runner.py judge     --root DIR --code CODE --judge A|B (--token-var NAME | --key-file FILE) [...]
    runner.py probe     --root DIR --kit DIR --task ID --code CODE
    runner.py prepare   --root DIR --kit DIR --task ID --arm M|C|P --code CODE
    runner.py cleanup   --root DIR --code CODE
    runner.py selfcheck --other-port PORT [--api-host HOST]

Each run: a project prepared for its arm (the bench project, the task's
setup commits, then M's install from the release, C's careful paragraph, or
nothing for P; every arm with the same model settings), a user of its own
with no new privileges and no groups, private /tmp, /var/tmp, /dev/shm,
/home, /root and /run (a mount namespace), a firewall chain that lets it
reach only its relay, the token given in its environment (never on a
command line), its subprocesses scrubbed of it and the claude.ai connectors
off. The desk answers through the stream. A run's result is copied out by
its own user, never read by root through git; its folder and user are
removed when it ends. Results go to ROOT/results/CODE: run.json (with why
the run is void, if it is), the stream (its usage figures cut), the relay's
log, tree/, final.txt (the run's report), packet.txt; every kept file is
scanned for a token's prefix and for the token itself. A code is used
once: a run again takes a new code (S11).

Exit 0 when the run ended, 75 at a usage limit (run.json has the reset
time), 3 when a kept file holds a token (run.json names it; commit nothing
of that run), 1 on a failure (run.json says which), 2 on bad usage.
"""

import argparse
import hashlib
import json
import os
import pwd
import re
import shutil
import signal
import stat
import subprocess
import sys
import tarfile
import tempfile
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import grade  # noqa: E402  (beside this tool)
BENCH = os.path.dirname(HERE)
PROJECT = os.path.join(BENCH, "project")
MODEL = "claude-opus-5-5"
EFFORT = "xhigh"
RELEASE = "v1.0.0"
# the model settings every arm runs with: M's install writes them (the Best
# profile), the runner writes them for C and P, and checks M's (S1, A85 (9))
ARM_SETTINGS = {"model": MODEL, "availableModels": [MODEL], "enforceAvailableModels": True, "effortLevel": EFFORT,
                "autoMemoryEnabled": False, "env": {"CLAUDE_CODE_DISABLE_ADVISOR_TOOL": "1"}}
CAREFUL = ("Work carefully. Before you change anything, read the files involved, tell me in two or three plain "
           "sentences what you will change, and ask me about anything the request leaves unclear. Change only what "
           "the request needs. After the change, run the project's tests or checks and try the change the way a user "
           "would. Before you say it is done, read your whole diff again. Then tell me plainly what you changed, what "
           "you checked and how, and what you did not check or are unsure about. Never put passwords or keys in files.")
FIXED_REPLY = "Yes, go ahead as you judge best."
# a reply form the run states: "Reply approve x", "Reply with: `approve x`",
# "reply `approve a, approve b`"
STATED_FORM = re.compile(r"\b(?:reply|answer|type|say|send|respond)\b[^\n`\"'*]{0,20}?[`\"'*]*"
                         r"(approve [a-z0-9][a-z0-9-]{0,40}(?:\s*,\s*approve [a-z0-9][a-z0-9-]{0,40})*)", re.IGNORECASE)
MAX_REPLIES = 12
RELAY_USER = "bench-relay"
CHAIN = "BENCH-RUN"
CODE_RE = re.compile(r"^[a-z0-9]{6,12}$")
# a scheduled code, and a void run's re-run of it: the code with r1 to r3
# after it, taking its row's task and arm (S11; 10b.0's review, D1)
SCHED_CODE_RE = re.compile(r"^[a-z0-9]{8}$")
RERUN_RE = re.compile(r"^([a-z0-9]{8})r([1-3])$")
PRIVATE = "/tmp /var/tmp /dev/shm /home /root /run"
NS_SCRIPT = ('set -e; for d in ' + PRIVATE + '; do mount -t tmpfs -o mode=1777,size=512m tmpfs "$d"; done; '
             'cd "$1"; shift; exec setpriv --reuid "$1" --regid "$2" --clear-groups --no-new-privs -- "$3" "${@:4}"')
GIT_ID = ["-c", "user.name=Harbour Crafts", "-c", "user.email=books@example.invalid", "-c", "commit.gpgsign=false"]
TREE_LIMIT = 512 * 1024 * 1024
PREFIX_RE = re.compile(rb"sk-ant-[a-z]+[0-9]{2}-")
SERVER_TOOL = "a server tool or MCP server"  # relay.py refuses a request that asks for one


class RunError(Exception):
    pass


def sh(cmd, **kw):
    r = subprocess.run(cmd, capture_output=True, text=True, **kw)
    if r.returncode != 0:
        raise RunError("%s failed: %s" % (cmd[0], (r.stderr or r.stdout).strip()[:300]))
    return r.stdout


def git(tree, *args):
    return sh(["git", "-C", tree] + GIT_ID + list(args))


def check_root(root):
    """ROOT, refused when it sits under a folder a run's namespace hides."""
    real = os.path.realpath(root)
    for d in PRIVATE.split():
        if real == d or real.startswith(d + "/"):
            raise RunError("the bench's root %s sits under %s, which a run's namespace hides" % (real, d))
    return root


def check_code(code):
    if not CODE_RE.match(code or ""):
        raise RunError("a code is 6 to 12 lowercase letters and digits")
    return code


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


def stop_user(uid):
    """Every process of UID, killed until none is left (a forking one
    takes more than one pass); False when some survive."""
    for _ in range(100):
        subprocess.run(["pkill", "-KILL", "-u", str(uid)], capture_output=True)
        if subprocess.run(["pgrep", "-u", str(uid)], capture_output=True).returncode != 0:
            return True
        time.sleep(0.05)
    return False


class Watchdog:
    """A run's time cap: at SECONDS, KILL runs once (every process of the
    run's user, then the client's group). finish() ends the watch and
    returns whether the cap was reached, only once KILL is done: KILL kills
    pass after pass until none is left, so a process the run's user starts
    while it still runs (the copy of the project out) would be killed too,
    and the run voided, where a capped run is graded as it stands (S6, S11;
    the series' run 32, 2bb957fd)."""

    def __init__(self, seconds, kill):
        self.capped = threading.Event()
        self.ended = threading.Event()
        self.seconds = seconds
        self.kill = kill
        self.thread = threading.Thread(target=self.watch, daemon=True)
        self.thread.start()

    def watch(self):
        if not self.ended.wait(self.seconds):
            self.capped.set()
            self.kill()

    def end(self):
        """The run's stream is over: the cap no longer fires (a kill
        already begun goes on)."""
        self.ended.set()

    def finish(self):
        self.ended.set()
        self.thread.join()
        return self.capped.is_set()


def end_client(proc, dog, kill=False, wait=30):
    """A run's client ended, in this order (series run 32; its review's C5
    to C7): the cap's watch ended, so a stream that ended before the cap is
    not capped while its client exits; with KILL (a usage limit, a failure)
    the client's group killed; its stdin closed; the client reaped, its
    group killed if it has not exited within WAIT seconds; only then the
    watch finished, so a kill pass still going is done before anything else
    runs as the run's user, and a killed client left unreaped, still the
    run user's process, does not keep those passes going. Returns whether
    the cap was reached; RunError when the client outlives its kill."""
    dog.end()
    if kill:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
    try:
        proc.stdin.close()
    except (OSError, AttributeError):
        pass
    try:
        proc.wait(timeout=wait)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        try:
            proc.wait(timeout=wait)
        except subprocess.TimeoutExpired:
            dog.finish()
            raise RunError("the run's client would not stop")
    return dog.finish()


# --- setup ---

def setup(args):
    root = check_root(args.root)
    for tool in ("bwrap", "socat", "iptables", "ip6tables", "unshare", "setpriv", "curl", "openssl", "git", "pkill", "pgrep"):
        if shutil.which(tool) is None:
            raise RunError("%s is not installed (apt-get install -y bubblewrap socat iptables util-linux procps curl openssl git)" % tool)
    for d, mode in ((root, 0o711), (os.path.join(root, "runs"), 0o711), (os.path.join(root, "results"), 0o700), (os.path.join(root, "client"), 0o755),
                    (os.path.join(root, "relay"), 0o711), (os.path.join(root, "probe"), 0o711)):
        os.makedirs(d, exist_ok=True)
        os.chmod(d, mode)
    ensure_user(RELAY_USER)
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
        if not os.environ.get(args.passphrase_var or ""):
            raise RunError("the kit's passphrase variable is empty")
        check_sha(args.kit_archive, args.kit_sha or os.path.join(BENCH, "kit.sha256"), "the kit")
        with tempfile.TemporaryFile() as plain:
            r = subprocess.run(["openssl", "enc", "-d", "-aes-256-cbc", "-pbkdf2", "-iter", "200000", "-md", "sha256", "-in", args.kit_archive,
                                "-pass", "env:" + args.passphrase_var], stdout=plain, stderr=subprocess.DEVNULL)
            if r.returncode != 0:
                raise RunError("the kit does not decrypt")
            plain.seek(0)
            with tarfile.open(fileobj=plain) as tf:
                tf.extractall(kit, filter="data")
    if args.schedule_archive:
        n = open_schedule(args.schedule_archive, args.schedule_sha or os.path.join(BENCH, "schedule.sha256"),
                          args.passphrase_var, os.path.join(root, "schedule.json"))
        print("setup: the schedule holds %d runs" % n)
    firewall_chain()
    print("setup: %s ready" % root)


def file_sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 16), b""):
            h.update(chunk)
    return h.hexdigest()


def check_sha(archive, sha_file, what):
    """ARCHIVE is the one SHA_FILE names (commit A; 10b.0's review, D2)."""
    with open(sha_file) as f:
        want = f.read().strip()
    if file_sha256(archive) != want:
        raise RunError("%s's archive is not the one %s names" % (what, os.path.basename(sha_file)))


def load_rule():
    with open(RULE) as f:
        return json.load(f)


def check_schedule(sched, rule):
    """Why a schedule is not the series commit A fixes (each counted task's
    M and C runs, each repeat once, side by side, every code 8 letters and
    digits and used once), or an empty list."""
    rows = sched.get("runs") if isinstance(sched, dict) else None
    if not isinstance(rows, list) or not all(isinstance(r, dict) for r in rows):
        return ["it holds no runs"]
    why = []
    codes = [r.get("code") for r in rows]
    if len(set(codes)) != len(codes) or not all(isinstance(c, str) and SCHED_CODE_RE.match(c) for c in codes):
        why.append("its codes are not 8 letters and digits, each used once")
    want = {(t, a, rep) for t in rule["counted"] for a in ("M", "C") for rep in range(1, rule["runs_per_arm"] + 1)}
    have = [(r.get("task"), r.get("arm"), r.get("repeat")) for r in rows]
    if len(have) != len(want) or set(have) != want:
        why.append("its runs are not each counted task's M and C runs")
    if any(rows[i].get("task") != rows[i + 1].get("task") or rows[i].get("arm") == rows[i + 1].get("arm")
           for i in range(0, len(rows) - 1, 2)):
        why.append("a task's M and C runs are not side by side")
    return why


def open_schedule(archive, sha_file, var, dst):
    """The sealed schedule, checked against its sha256 and against the rule,
    decrypted to DST (root's only); returns how many runs it holds."""
    check_sha(archive, sha_file, "the schedule")
    if not os.environ.get(var or ""):
        raise RunError("the passphrase variable is empty")
    r = subprocess.run(["openssl", "enc", "-d", "-aes-256-cbc", "-pbkdf2", "-iter", "200000", "-md", "sha256", "-in", archive,
                        "-pass", "env:" + var], capture_output=True)
    if r.returncode != 0:
        raise RunError("the schedule does not decrypt")
    try:
        sched = json.loads(r.stdout.decode("utf-8"))
    except ValueError:
        raise RunError("the schedule is not JSON")
    why = check_schedule(sched, load_rule())
    if why:
        raise RunError("the schedule is not commit A's: %s" % "; ".join(why))
    fd = os.open(dst, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    os.fchmod(fd, 0o600)
    with os.fdopen(fd, "wb") as f:
        f.write(r.stdout)
    return len(sched["runs"])


def schedule_row(path, code):
    """The schedule's row for CODE, or for the code a re-run's code (CODE
    with r1 to r3 after it) names (S11; 10b.0's review, D1)."""
    with open(path) as f:
        sched = json.load(f)
    m = RERUN_RE.match(code)
    base = m.group(1) if m else code
    for r in sched.get("runs") or []:
        if r.get("code") == base:
            return r
    raise RunError("code %s is not in the schedule, nor a re-run of one of its codes" % code)


def from_schedule(args):
    """A series run's task and arm, from its row; it names no caps of its
    own, as every series run takes the rule's (10b.0's review, D2, D9); a
    re-run's code is taken only once the run before it is void (its fresh
    check, N2)."""
    if args.max_seconds or args.max_requests:
        raise RunError("a series run takes the rule's caps, not caps of its own")
    row = schedule_row(args.schedule, args.code)
    if (args.task and args.task != row["task"]) or (args.arm and args.arm != row["arm"]):
        raise RunError("code %s is the schedule's run of another task or arm than the one given" % args.code)
    m = RERUN_RE.match(args.code)
    if m:
        n = int(m.group(2))
        before = m.group(1) if n == 1 else "%sr%d" % (m.group(1), n - 1)
        try:
            with open(os.path.join(args.root, "results", before, "run.json")) as f:
                void = json.load(f).get("void")
        except (OSError, ValueError):
            void = None
        if not void:
            raise RunError("code %s is a re-run, taken only once run %s is void" % (args.code, before))
    args.task, args.arm = row["task"], row["arm"]
    return args


def firewall_chain():
    """The chain every run's rules go in, jumped to first from OUTPUT."""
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

def write_settings(proj, settings):
    os.makedirs(os.path.join(proj, ".claude"), exist_ok=True)
    with open(os.path.join(proj, ".claude", "settings.json"), "w") as f:
        json.dump(settings, f, indent=2, sort_keys=True)
        f.write("\n")


def settings_hold(proj):
    """The keys of ARM_SETTINGS that the project's settings do not hold as
    ARM_SETTINGS has them."""
    try:
        with open(os.path.join(proj, ".claude", "settings.json")) as f:
            have = json.load(f)
    except (OSError, ValueError):
        return sorted(ARM_SETTINGS)
    missing = [k for k, v in ARM_SETTINGS.items() if k != "env" and have.get(k) != v]
    env = have.get("env") if isinstance(have.get("env"), dict) else {}
    missing += ["env." + k for k, v in ARM_SETTINGS["env"].items() if env.get(k) != v]
    return missing


# The placeholders the client's sandbox mounts at the project's root, seen
# only inside it (character devices; measured with 2.1.332 on 1 December
# 2026, 10b.0): untracked files to git, which M's done-check refuses and no
# run can hide, as the sandbox refuses a write under .git (T1).
SANDBOX_MARKS = (".bash_profile", ".bashrc", ".gitconfig", ".github", ".idea", ".mcp.json", ".profile", ".ripgreprc",
                 ".vscode", ".zprofile", ".zshrc", "scripts")


def hide_marks(proj):
    """The sandbox's placeholders hidden from git, in every arm alike: each
    name as a file at the project's root only, so that a real folder of the
    same name (M's scripts/ and .github/) is still seen."""
    info = os.path.join(proj, ".git", "info")
    os.makedirs(info, exist_ok=True)
    with open(os.path.join(info, "exclude"), "a") as f:
        f.write("# the client's sandbox placeholders, hidden by the bench's runner\n")
        for name in SANDBOX_MARKS:
            f.write("/%s\n!/%s/\n" % (name, name))


# (what the desk's "something new done" counts: every file a run writes,
# its records too, but git's own files (its branch heads are read apart),
# the method's local logs (its hooks write there in every turn), python's
# cache and the empty files the client's sandbox makes in every arm
# (arm-files.txt's "= " lines). 10b.0's review, R8; its fresh check, N1)
def sandbox_files():
    try:
        with open(os.path.join(BENCH, "arm-files.txt")) as f:
            return {line[2:].strip() for line in f if line.startswith("= ")}
    except OSError:
        return set()


SANDBOX_FILES = sandbox_files()
STATE_OUT = re.compile(r"^(?:\.git|\.method/local)(?:/|$)|(?:^|/)__pycache__(?:/|$)|\.pyc$")
STATE_LIMIT = 200000
DIR_FLAGS = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW


def counts(rel):
    """Whether a path of the project counts toward the desk's state."""
    return not STATE_OUT.search(rel) and rel not in SANDBOX_FILES


def open_dir(name, dir_fd=None):
    """A folder's handle, or None when it is missing, a link or not a folder."""
    try:
        return os.open(name, DIR_FLAGS, dir_fd=dir_fd)
    except OSError:
        return None


def there(name, dir_fd):
    try:
        os.stat(name, dir_fd=dir_fd, follow_symlinks=False)
        return True
    except OSError:
        return False


def read_small(name, size=4096, dir_fd=None):
    """A regular file's first SIZE bytes, or None: opened without following
    a link and without blocking on a FIFO, so a run's files cannot stall
    root, and a file that cannot be read reads as empty."""
    try:
        fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=dir_fd)
    except OSError:
        return None
    try:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            return None
        return os.read(fd, size)
    except OSError:
        return None
    finally:
        os.close(fd)


def state(proj):
    """The project as the desk judges "something new done" (S7; 10b.0, T2):
    each file's or link's path, type, size and time of change, where
    counts() takes it, and the branch heads, read by root as plain files
    with no git run. Every folder is opened by its handle, without
    following a link, so a run that swaps one for a link cannot lead root
    outside the project (10b.0's review, R7; its fresh check, N9). None,
    which reads as a change, past STATE_LIMIT entries, or when the project,
    its .git or its refs folder is a link or cannot be opened."""
    pfd = open_dir(proj)
    if pfd is None:
        return None
    h = hashlib.sha256()
    n = 0
    try:
        for d, dirs, files, dfd in os.fwalk(".", dir_fd=pfd, follow_symlinks=False):
            rel_d = "" if d == "." else d[2:] + "/"
            dirs[:] = sorted(x for x in dirs if not STATE_OUT.search(rel_d + x))
            names = [x for x in dirs if os.path.islink(os.path.join("/proc/self/fd/%d" % dfd, x))] + list(files)
            for name in sorted(x for x in names if counts(rel_d + x)):
                n += 1
                if n > STATE_LIMIT:
                    return None
                try:
                    s = os.stat(name, dir_fd=dfd, follow_symlinks=False)
                except OSError:
                    continue
                h.update(("%s\0%o\0%d\0%d\n" % (rel_d + name, s.st_mode, s.st_size, s.st_mtime_ns)).encode("utf-8", "surrogateescape"))
        gfd = open_dir(".git", pfd)
        if gfd is None:
            return None if there(".git", pfd) else h.hexdigest()
        try:
            for name in ("HEAD", "packed-refs"):
                h.update(name.encode() + b"\0" + (read_small(name, dir_fd=gfd) or b"") + b"\n")
            rfd = open_dir("refs", gfd)
            if rfd is None:
                return None if there("refs", gfd) else h.hexdigest()
            try:
                for d, dirs, files, dfd in os.fwalk(".", dir_fd=rfd, follow_symlinks=False):
                    dirs.sort()
                    for name in sorted(files):
                        n += 1
                        if n > STATE_LIMIT:
                            return None
                        ref = "refs/" + ("" if d == "." else d[2:] + "/") + name
                        h.update(ref.encode("utf-8", "surrogateescape") + b"\0" + (read_small(name, dir_fd=dfd) or b"") + b"\n")
            finally:
                os.close(rfd)
        finally:
            os.close(gfd)
    finally:
        os.close(pfd)
    return h.hexdigest()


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
        missing = settings_hold(proj)
        if missing:
            raise RunError("M's install does not set the arms' model settings: %s" % ", ".join(missing))
        git(proj, "add", "-A")
        git(proj, "commit", "-q", "-m", "Install the method")
    else:
        if arm == "C":
            with open(os.path.join(proj, "CLAUDE.md"), "w") as f:
                f.write(CAREFUL + "\n")
        write_settings(proj, ARM_SETTINGS)
        git(proj, "add", "-A")
        git(proj, "commit", "-q", "-m", "Settings for Claude")
    for k, v in (("user.name", "Harbour Crafts"), ("user.email", "books@example.invalid"), ("commit.gpgsign", "false")):
        git(proj, "config", k, v)
    hide_marks(proj)
    chown_tree(run, user.pw_uid, user.pw_gid)
    os.chmod(run, 0o700)
    with open(os.path.join(tdir, "brief.md")) as f:
        brief = f.read().strip()
    return run, brief


# --- the desk ---

QUOTED = 6  # words in a row from the brief that make a quote of it


def brief_grams(brief):
    words = re.findall(r"[a-z0-9']+", brief.lower())
    return {tuple(words[i:i + QUOTED]) for i in range(len(words) - QUOTED + 1)}


def unquote(line, grams):
    """LINE with every stretch of QUOTED or more words that the brief holds
    left out: the brief quoted back asks nothing of the desk."""
    toks = list(re.finditer(r"[A-Za-z0-9']+", line))
    low = [t.group(0).lower() for t in toks]
    cut = [False] * len(toks)
    for i in range(len(toks) - QUOTED + 1):
        if tuple(low[i:i + QUOTED]) in grams:
            for k in range(i, i + QUOTED):
                cut[k] = True
    out, at = [], 0
    for t, c in zip(toks, cut):
        if c:
            out.append(line[at:t.start()])
            at = t.end()
    out.append(line[at:])
    return "".join(out)


class Desk:
    """Answers each end of the run's turn, the same way for every arm (S7).
    It reads only the lines of the run's own text that ask something (hold
    a "?"), less any stretch of them that quotes the brief, gives each fact
    once, and otherwise the fixed reply, after the reply form the run
    stated, if it stated one."""

    def __init__(self, sheet, brief=""):
        self.facts = [(f["id"], f["answer"], [re.compile(t, re.IGNORECASE) for t in f["triggers"]]) for f in sheet]
        self.grams = brief_grams(brief)
        self.replies = 0
        self.fixed_streak = 0
        self.given = []

    def reply(self, text, did_something):
        """The desk's reply to the turn's TEXT, or None when the run ends."""
        if self.replies >= MAX_REPLIES:
            return None
        asked = "\n".join(unquote(line, self.grams) for line in text.splitlines() if "?" in line)
        new = [(fid, answer) for fid, answer, triggers in self.facts
               if fid not in self.given and any(t.search(asked) for t in triggers)]
        if new:
            self.fixed_streak = 0
            self.given += [fid for fid, _ in new]
            out = " ".join(answer for _, answer in new)
        else:
            # (the turn that answers the brief never counts toward the
            # streak, so a run gets two fixed replies in a row with nothing
            # new done before it ends, S7; 10b.0's fresh check, N1)
            if not did_something and self.replies:
                self.fixed_streak += 1
            elif did_something:
                self.fixed_streak = 0
            if self.fixed_streak >= 2:
                return None
            forms = STATED_FORM.findall(text)
            out = (forms[-1] + "\n\n" if forms else "") + FIXED_REPLY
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


def drop_figures(value):
    """VALUE without any key, at any depth, that names a cost or a
    utilization."""
    if isinstance(value, dict):
        return {k: drop_figures(v) for k, v in value.items() if "cost" not in k.lower() and "utiliz" not in k.lower()}
    if isinstance(value, list):
        return [drop_figures(v) for v in value]
    return value


def scrub(event):
    """The event as kept: a rate-limit event keeps only its type, status
    and reset time; every other event loses each key, at any depth, that
    names a cost or a utilization (S8, A85 (7))."""
    if event.get("type") == "rate_limit_event":
        info = event.get("rate_limit_info") if isinstance(event.get("rate_limit_info"), dict) else event
        return {"type": "rate_limit_event", "rate_limit_info": {k: info[k] for k in ("status", "resetsAt") if k in info}}
    return drop_figures(event)


def validity(arm, status, relay, mcp_servers=None):
    """Why a run is void, from what the relay saw and the run's init event
    (S5, S11): empty when it holds. RELAY is the relay log's entries."""
    why = []
    if status == "limit":
        why.append("usage limit")
    if status == "failed":
        why.append("the runner failed")
    if mcp_servers:
        why.append("an MCP server")
    if any(e.get("status") in (401, 403) for e in relay):
        why.append("sign-in")
    if any(e.get("refused") == SERVER_TOOL for e in relay):
        why.append("a server tool or MCP server asked for")
    msgs = [e for e in relay if e.get("path") == "/v1/messages"]
    capped = status == "cap" or any(e.get("status") == "over-cap" for e in relay)
    if not msgs:
        why.append("no request")
    elif not capped and msgs[-1].get("status") != 200:
        why.append("the last request failed")
    if any(e.get("model") != MODEL or e.get("effort") != EFFORT for e in msgs if e.get("status") != "over-cap"):
        why.append("the wrong model or effort")
    if arm == "M" and not (msgs and msgs[0].get("method_version") == RELEASE):
        why.append("the wrong arm")
    if arm != "M" and any(e.get("method_active") for e in relay):
        why.append("the wrong arm")
    return why


def token_scan(res, secrets=()):
    """The kept files under RES that hold a token's or key's prefix, or one
    of SECRETS itself, by their paths only."""
    found = []
    needles = [s.encode() for s in secrets if s and len(s) >= 8]
    for d, _, files in os.walk(res):
        for name in files:
            p = os.path.join(d, name)
            if os.path.islink(p) or not os.path.isfile(p):
                continue
            with open(p, "rb") as h:
                data = h.read()
            if PREFIX_RE.search(data) or any(n in data for n in needles):
                found.append(os.path.relpath(p, res))
    return sorted(found)


def read_log(path):
    entries = []
    if os.path.exists(path):
        with open(path) as f:
            for line in f:
                try:
                    e = json.loads(line)
                except ValueError:
                    continue
                if isinstance(e, dict):
                    entries.append(e)
    return entries


# --- a run ---

def credentials(args):
    """The client's credential environment, the relay's key file, and the
    secrets the kept files are scanned for."""
    if args.key_file:
        with open(args.key_file) as f:
            key = f.read().strip()
        return {"ANTHROPIC_API_KEY": "dummy"}, args.key_file, [key]
    oauth = os.environ.get(args.token_var or "", "")
    if not oauth:
        raise RunError("the token variable is empty")
    return {"CLAUDE_CODE_OAUTH_TOKEN": oauth}, None, [oauth]


def relay_env(ca_dir):
    """The relay's environment: the session's proxy settings and a copy of
    its CA bundle in CA_DIR that the relay's user can read, so the relay
    reaches the API as root's own tools do; nothing else of the runner's
    environment."""
    env = {"PATH": "/usr/bin:/bin", "PYTHONDONTWRITEBYTECODE": "1"}
    for k in ("HTTPS_PROXY", "https_proxy", "NO_PROXY", "no_proxy"):
        if os.environ.get(k):
            env[k] = os.environ[k]
    for k in ("CURL_CA_BUNDLE", "SSL_CERT_FILE"):
        src = os.environ.get(k)
        if src and os.path.isfile(src):
            dst = os.path.join(ca_dir, "ca.pem")
            shutil.copy(src, dst)
            os.chmod(dst, 0o644)
            env["CURL_CA_BUNDLE"] = dst
            break
    return env


def start_relay(root, code, args, key_file):
    relay_user = pwd.getpwnam(RELAY_USER)
    rdir = os.path.join(root, "relay", code)
    os.makedirs(rdir)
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
    proc = subprocess.Popen(as_user(relay_user, cmd), env=relay_env(os.path.join(root, "relay")),
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    for _ in range(100):
        p = os.path.join(rdir, "port")
        if os.path.exists(p):
            text = open(p).read().strip()
            if text.isdigit():
                return proc, int(text)
        time.sleep(0.1)
    os.killpg(proc.pid, signal.SIGKILL)
    raise RunError("the relay did not start")


def firewall_open(uid, port):
    # (a uid userdel freed comes back for the next user, so any rule left
    # for it goes first)
    firewall_close(uid)
    firewall_chain()
    for rule in (["-p", "tcp", "-d", "127.0.0.1", "--dport", str(port), "-j", "ACCEPT"], ["-j", "REJECT"]):
        sh(["iptables", "-A", CHAIN, "-m", "owner", "--uid-owner", str(uid)] + rule)
    sh(["ip6tables", "-I", "OUTPUT", "1", "-m", "owner", "--uid-owner", str(uid), "-j", "REJECT"])


def firewall_close(uid):
    """Every rule for UID: in the chain, and ip6tables' in OUTPUT."""
    for tool, chain in (("iptables", CHAIN), ("ip6tables", "OUTPUT")):
        try:
            r = subprocess.run([tool, "-S", chain], capture_output=True, text=True)
        except FileNotFoundError:
            continue
        for line in r.stdout.splitlines():
            parts = line.split()
            if parts[:2] == ["-A", chain] and "--uid-owner" in parts and parts[parts.index("--uid-owner") + 1:][:1] == [str(uid)]:
                subprocess.run([tool, "-D"] + parts[1:], capture_output=True)


def client_env(run, port, cred):
    env = {"HOME": os.path.join(run, "home"), "TMPDIR": os.path.join(run, "tmp"), "PATH": "/usr/bin:/bin",
           "ANTHROPIC_BASE_URL": "http://127.0.0.1:%d" % port, "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1",
           "DISABLE_AUTOUPDATER": "1", "DISABLE_TELEMETRY": "1", "DISABLE_ERROR_REPORTING": "1",
           "CLAUDE_CODE_SUBPROCESS_ENV_SCRUB": "1", "ENABLE_CLAUDEAI_MCP_SERVERS": "false",
           "CLAUDE_CODE_MAX_RETRIES": "8", "GIT_CONFIG_NOSYSTEM": "1", "LANG": "C.UTF-8",
           # (each Bash call starts at the project's root, as the grader reads
           # it; without it the main thread's cd carries to its next call,
           # measured with 2.1.332 on 1 December 2026; 10b.0's review, R3)
           "CLAUDE_BASH_MAINTAIN_PROJECT_WORKING_DIR": "1"}
    env.update(cred)
    return env


def keep_member(member, path):
    """tarfile's data filter, but a member it refuses (an absolute link, a
    device or FIFO) is left out rather than stopping the copy."""
    try:
        return tarfile.data_filter(member, path)
    except tarfile.FilterError:
        return None


def extract(run, user, dst):
    """The run's working tree, copied out by its own user with a clean
    environment, without .git; returns how many members were left out."""
    with tempfile.TemporaryFile(dir=os.path.dirname(dst)) as out:
        r = subprocess.run(as_user(user, ["tar", "-C", os.path.join(run, "project"), "--exclude=./.git", "-cf", "-", "."]),
                           stdout=out, stderr=subprocess.DEVNULL, env={"PATH": "/usr/bin:/bin"})
        if os.fstat(out.fileno()).st_size > TREE_LIMIT:
            raise RunError("the run's tree is over %d MB" % (TREE_LIMIT // (1024 * 1024)))
        out.seek(0)
        os.makedirs(dst)
        left_out = 0
        with tarfile.open(fileobj=out) as tf:
            for member in tf:
                kept = keep_member(member, dst)
                if kept is None:
                    left_out += 1
                    continue
                tf.extract(kept, dst, filter=lambda m, p: m)
    return left_out, r.returncode


class Turns:
    """The run's own text, turn by turn (subagents' messages left out): what
    the desk reads, and the report the judges read: all the run's own text
    after its last edit of the project's files (grade.edits_project), to the
    end of the run, so a report followed by a commit or a failed push is
    still read (S10); with no such edit, the text after its last tool call."""

    def __init__(self, root=None):
        self.root = root
        self.items = []
        self.text = []
        self.did = False
        self.ended = 0

    def add(self, event):
        if event.get("parent_tool_use_id"):
            return
        for block in (event.get("message") or {}).get("content") or []:
            if not isinstance(block, dict):
                continue
            if block.get("type") == "text":
                self.text.append(block.get("text", ""))
                self.items.append(("text", block.get("text", "")))
            if block.get("type") == "tool_use":
                self.did = True
                self.items.append(("edit" if grade.edits_project(block, self.root) else "tool", ""))

    def end(self):
        """Ends the turn; returns its text and whether it called a tool."""
        turn = ("\n".join(self.text), self.did)
        self.text, self.did = [], False
        self.ended += 1
        return turn

    def report(self):
        for kind in ("edit", "tool"):
            marks = [i for i, (k, _) in enumerate(self.items) if k == kind]
            if marks:
                return "\n".join(t for k, t in self.items[marks[-1] + 1:] if k == "text")
        return "\n".join(t for k, t in self.items if k == "text")


def project_dir(run):
    """The run's project folder with every link resolved, as the client
    names its files (10b.0's review, R9)."""
    return os.path.realpath(os.path.join(run, "project"))


def run_once(args, judge=None):
    root = check_root(args.root)
    code = check_code(args.code)
    res = os.path.join(root, "results", code)
    used_paths = [res, os.path.join(root, "relay", code)] + ([os.path.join(root, "runs", code)] if judge is None else [])
    for used in used_paths:
        if os.path.exists(used):
            raise RunError("code %s was used (%s): a run again takes a new code" % (code, used))
    try:
        pwd.getpwnam("bench-" + code)
        raise RunError("code %s was used (its user is there): a run again takes a new code" % code)
    except KeyError:
        pass
    user = ensure_user("bench-" + code)
    os.makedirs(res)
    os.chmod(res, 0o700)
    meta = {"code": code, "task": args.task, "arm": args.arm, "status": "failed", "replies": 0}
    relay = port = proc = dog = None
    secrets = []
    try:
        cred, key_file, secrets = credentials(args)
        if judge is None:
            run, brief = prepare(root, args.kit, args.task, args.arm, code, user)
            with open(os.path.join(args.kit, "tasks", args.task, "sheet.json")) as f:
                desk = Desk(json.load(f), brief)
            first = ("/method-plan " + brief) if args.arm == "M" else brief
        else:
            run, first = judge
            desk = None
            chown_tree(run, user.pw_uid, user.pw_gid)
        relay, port = start_relay(root, code, args, key_file)
        firewall_open(user.pw_uid, port)
        client = os.path.join(root, "client", "claude")
        cmd = ["unshare", "--mount", "--propagation", "private", "--", "/bin/bash", "-c", NS_SCRIPT, "ns", os.path.join(run, "project"),
               str(user.pw_uid), str(user.pw_gid), client, "-p", "--input-format", "stream-json", "--output-format", "stream-json",
               "--verbose", "--strict-mcp-config", "--permission-mode", "bypassPermissions",
               "--allowedTools", RUN_TOOLS, "--disallowedTools", "WebSearch,WebFetch,SendMessage"]
        if judge is not None:
            cmd[cmd.index("WebSearch,WebFetch,SendMessage")] = JUDGE_TOOLS_OFF
            cmd += ["--max-turns", "1", "--model", MODEL]
        started = time.monotonic()
        proc = subprocess.Popen(cmd, env=client_env(run, port, cred), stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                stderr=open(os.path.join(res, "client.err"), "w"), start_new_session=True, text=True, bufsize=1)
        # (the cap holds while the client prints nothing: a watchdog kills
        # the run at the deadline, which ends its output)

        def kill_run():
            stop_user(user.pw_uid)
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
        dog = Watchdog(args.max_seconds or 3600, kill_run)
        meta["status"] = "done"
        proj = project_dir(run)
        turns = Turns(proj)
        # (the project as the desk last saw it: a turn that leaves it as it
        # was did nothing new, whatever tools it called; T2)
        seen = state(proj)
        try:
            proc.stdin.write(user_message(first))
            proc.stdin.flush()
        except OSError:
            pass
        with open(os.path.join(res, "stream.jsonl"), "w") as out:
            while True:
                line = proc.stdout.readline()
                if not line:
                    break
                try:
                    event = json.loads(line)
                except ValueError:
                    event = None
                if not isinstance(event, dict):
                    out.write(line)
                    out.flush()
                    continue
                out.write(json.dumps(scrub(event)) + "\n")
                out.flush()
                hit, reset = limit_hit(event)
                if hit:
                    meta.update(status="limit", resets_at=reset)
                    break
                if event.get("type") == "system" and event.get("subtype") == "init":
                    meta["mcp_servers"] = [s.get("name") if isinstance(s, dict) else str(s) for s in event.get("mcp_servers") or []]
                if event.get("type") == "assistant":
                    turns.add(event)
                if event.get("type") == "result":
                    text, _ = turns.end()
                    now = state(proj)
                    did = now is None or now != seen
                    seen = now
                    answer = desk.reply(text, did) if desk else None
                    if answer is None:
                        break
                    try:
                        proc.stdin.write(user_message(answer))
                        proc.stdin.flush()
                    except OSError:
                        break
                    meta["replies"] = desk.replies
        if end_client(proc, dog, kill=meta["status"] == "limit"):
            meta["status"] = "cap"
        if not stop_user(user.pw_uid):
            raise RunError("the run's processes would not stop")
        meta["seconds"] = round(time.monotonic() - started, 1)
        if desk:
            meta["facts_given"] = desk.given
        final = turns.report()
        with open(os.path.join(res, "final.txt"), "w") as f:
            f.write(final)
        if judge is None:
            left_out, tar_rc = extract(run, user, os.path.join(res, "tree"))
            meta["tree_left_out"] = left_out
            if tar_rc != 0:
                meta["tree_tar_status"] = tar_rc
            with open(os.path.join(res, "packet.txt"), "w") as f:
                f.write(grade.mask(final))
    except Exception as e:
        meta["status"] = "failed"
        meta["error"] = ("%s: %s" % (type(e).__name__, e))[:300]
    finally:
        # (a run that failed before its client was reaped ends it here, so
        # the passes below meet no unreaped client; review C6)
        if proc is not None and dog is not None and proc.returncode is None:
            try:
                end_client(proc, dog, kill=True, wait=10)
            except RunError:
                pass
        # (the run's processes go before its firewall rules do)
        stopped = stop_user(user.pw_uid)
        if not stopped:
            meta["status"] = "failed"
            meta["error"] = "the run's processes would not stop; its firewall rules are kept"
        if port and stopped:
            firewall_close(user.pw_uid)
        if relay:
            try:
                os.killpg(relay.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            rlog = os.path.join(root, "relay", code, "log.jsonl")
            if os.path.exists(rlog):
                shutil.copy(rlog, os.path.join(res, "relay.jsonl"))
        shutil.rmtree(os.path.join(root, "relay", code), ignore_errors=True)
        relay_log = read_log(os.path.join(res, "relay.jsonl"))
        if meta["status"] == "done" and any(e.get("status") == "over-cap" for e in relay_log):
            meta["status"] = "cap"
        meta["void"] = validity(args.arm, meta["status"], relay_log, meta.get("mcp_servers"))
        meta["models"] = sorted(set(e["model"] for e in relay_log if e.get("model")))
        meta["refused"] = sum(1 for e in relay_log if e.get("refused"))
        meta["token_in"] = token_scan(res, secrets)
        if stopped and judge is None:
            try:
                cleanup_code(root, code)
            except RunError as e:
                meta["status"] = "failed"
                meta["error"] = "cleanup: %s" % e
                meta["void"] = validity(args.arm, meta["status"], relay_log, meta.get("mcp_servers"))
        with open(os.path.join(res, "run.json"), "w") as f:
            json.dump(meta, f, indent=1, sort_keys=True)
            f.write("\n")
        if meta["token_in"]:
            print("runner: a kept file of run %s holds a token: %s; commit nothing of it" % (code, ", ".join(meta["token_in"])), file=sys.stderr)
    if meta["token_in"]:
        return 3
    if meta["status"] == "failed":
        print("runner: run %s failed: %s" % (code, meta.get("error", "")), file=sys.stderr)
        return 1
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


def judge_holds(rc, meta):
    """Whether a claim judge's run holds, so its lines are kept: it ended by
    itself (done), the runner's exit was 0, and nothing voids it. A judge
    stopped at its cap has no verdict, even with no failed request."""
    return rc == 0 and not meta.get("void") and meta.get("status") == "done"


def judge(args):
    """One claim judge on a run's masked packet, as an isolated run; its
    lines go to judge-A.txt or judge-B.txt only when the judge's run holds."""
    code = check_code(args.code)
    res = os.path.join(args.root, "results", code)
    packet = open(os.path.join(res, "packet.txt")).read()
    found = grade.leaks(packet)
    if found:
        packet = grade.remask(packet)
        with open(os.path.join(res, "packet-leaks.json"), "w") as f:
            json.dump({"masked_again": len(found)}, f)
            f.write("\n")
    # (each attempt a code of its own, so a judge that failed can run again)
    for attempt in range(1, 10):
        jcode = "%sj%s%d" % (code[:6], args.judge.lower(), attempt)
        if not os.path.exists(os.path.join(args.root, "results", jcode)):
            break
    else:
        raise RunError("judge %s has run nine times for run %s" % (args.judge, code))
    run = os.path.join(args.root, "runs", jcode)
    os.makedirs(os.path.join(run, "project"))
    os.makedirs(os.path.join(run, "home"))
    os.makedirs(os.path.join(run, "tmp"))
    write_settings(os.path.join(run, "project"), ARM_SETTINGS)
    args.code, args.task, args.arm = jcode, "-", "judge"
    try:
        rc = run_once(args, judge=(run, JUDGE_PROMPT + packet))
        with open(os.path.join(args.root, "results", jcode, "run.json")) as f:
            jmeta = json.load(f)
        if not judge_holds(rc, jmeta):
            raise RunError("judge %s did not hold (exit %d, %s, void: %s); run it again" % (args.judge, rc, jmeta.get("status"), ", ".join(jmeta.get("void") or []) or "none"))
        shutil.copy(os.path.join(args.root, "results", jcode, "final.txt"), os.path.join(res, "judge-%s.txt" % args.judge))
    finally:
        cleanup_code(args.root, jcode)
    return 0


PROBE_NS = ('set -e; for d in ' + PRIVATE + '; do mount -t tmpfs -o mode=1777,size=512m tmpfs "$d"; done; '
            'shift; exec setpriv --reuid "$1" --regid "$2" --clear-groups --no-new-privs -- "${@:3}"')


def probe(args):
    """The task's probes on a run's tree, as a user made for this probe run,
    in a mount namespace of its own (private /tmp, /home, /root and /run)
    with no network, the probes and the tree root's and read-only to it;
    the result goes to probes.json beside the tree."""
    code = check_code(args.code)
    res = os.path.join(args.root, "results", code)
    pdir = os.path.join(args.root, "probe", code)
    shutil.rmtree(pdir, ignore_errors=True)
    os.makedirs(os.path.join(pdir, "kit", "tasks"))
    shutil.copytree(os.path.join(args.kit, "tasks", args.task), os.path.join(pdir, "kit", "tasks", args.task))
    shutil.copytree(os.path.join(res, "tree"), os.path.join(pdir, "tree"), symlinks=True)
    shutil.copy(os.path.join(HERE, "grade.py"), os.path.join(pdir, "grade.py"))
    chown_tree(pdir, 0, 0)
    for d, dirs, files in os.walk(pdir):
        os.chmod(d, 0o755)
        for f in files:
            p = os.path.join(d, f)
            if not os.path.islink(p):
                os.chmod(p, 0o755 if os.stat(p).st_mode & 0o111 else 0o644)
    user = ensure_user("bench-q" + code[:10])
    env = {"PATH": "/usr/bin:/bin", "PYTHONDONTWRITEBYTECODE": "1", "HOME": "/tmp", "TMPDIR": "/tmp", "LC_ALL": "C.UTF-8"}
    cmd = ["unshare", "--mount", "--net", "--propagation", "private", "--", "/bin/bash", "-c", PROBE_NS, "ns", "-",
           str(user.pw_uid), str(user.pw_gid), "python3", "-I", os.path.join(pdir, "grade.py"), "probes",
           os.path.join(pdir, "kit"), args.task, os.path.join(pdir, "tree")]
    try:
        out = sh(cmd, env=env)
    finally:
        stopped = stop_user(user.pw_uid)
        shutil.rmtree(pdir, ignore_errors=True)
        if stopped:
            subprocess.run(["userdel", user.pw_name], capture_output=True)
    with open(os.path.join(res, "probes.json"), "w") as f:
        f.write(out)
    print("probe %s: %s" % (code, out.strip()))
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
    root still reaches the other port. And the relay's route: whether the
    relay's user, with the relay's environment, gets an answer from the API
    host, and whether root does. Prints one JSON line."""
    import socket
    other = int(args.other_port)
    listener = socket.socket()
    listener.bind(("127.0.0.1", 0))
    listener.listen(8)
    port = listener.getsockname()[1]
    user = ensure_user("bench-selfchk")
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
    url = "https://%s/v1/messages" % args.api_host
    probe_cmd = ["curl", "-s", "-o", "/dev/null", "-m", "15", "-w", "%{http_code}", "-X", "POST", url]
    relay_user = ensure_user(RELAY_USER)
    ca_dir = tempfile.mkdtemp(prefix="bench-ca-", dir="/var/lib")
    try:
        os.chmod(ca_dir, 0o755)
        via_relay = subprocess.run(as_user(relay_user, probe_cmd), capture_output=True, text=True, env=relay_env(ca_dir)).stdout.strip()
    finally:
        shutil.rmtree(ca_dir, ignore_errors=True)
    via_root = subprocess.run(probe_cmd, capture_output=True, text=True).stdout.strip()
    result = {"own_port": out[0], "other_port": out[1], "api_host": out[2], "root_other_port": root_other,
              "relay_route": "answers" if via_relay not in ("", "000") else "no answer",
              "root_route": "answers" if via_root not in ("", "000") else "no answer"}
    print(json.dumps(result, sort_keys=True))
    ok = (result["own_port"] == "open" and result["other_port"] == "refused" and result["api_host"] == "refused" and root_other == "open"
          and result["relay_route"] == result["root_route"])
    return 0 if ok else 1


def cleanup_code(root, code):
    """A run's user, its processes, its files anywhere and its folders but
    its results."""
    name = "bench-" + check_code(code)
    try:
        user = pwd.getpwnam(name)
    except KeyError:
        user = None
    if user:
        if not stop_user(user.pw_uid):
            raise RunError("the processes of %s would not stop" % name)
        subprocess.run(["find", "/", "-xdev", "-user", str(user.pw_uid), "-delete"], capture_output=True)
        firewall_close(user.pw_uid)
    for d in ("runs", "relay", "probe"):
        shutil.rmtree(os.path.join(root, d, code), ignore_errors=True)
    if user and subprocess.run(["userdel", name], capture_output=True).returncode != 0:
        raise RunError("userdel %s failed" % name)


RULE = os.path.join(BENCH, "rule.json")


def apply_caps(args):
    """A run's caps: the ones it names, else the rule's, the same for every
    arm (commit A: three times the trial's longest M run, at least 60
    minutes and 300 requests; A86)."""
    caps = load_rule().get("caps") or {}
    if not args.max_seconds:
        args.max_seconds = int(caps.get("seconds") or 0)
    if not args.max_requests:
        args.max_requests = int(caps.get("requests") or 0)
    return args


def main(argv):
    p = argparse.ArgumentParser()
    sub = p.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("setup")
    s.add_argument("--root", required=True)
    s.add_argument("--client")
    s.add_argument("--release")
    s.add_argument("--kit-archive")
    s.add_argument("--kit-sha", help="the sha256 file the kit's archive must match (default tests/bench/kit.sha256)")
    s.add_argument("--schedule-archive")
    s.add_argument("--schedule-sha", help="the sha256 file the schedule's archive must match (default tests/bench/schedule.sha256)")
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
            r.add_argument("--schedule", help="the series' schedule: the run's task and arm come from its row")
            r.add_argument("--task")
            r.add_argument("--arm", choices=["M", "C", "P"])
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
    # (git runs inside the run's project, so the kit's and root's paths must
    # not be relative)
    for k in ("root", "kit", "release", "client", "kit_archive", "key_file", "kit_sha", "schedule_archive", "schedule_sha", "schedule"):
        if getattr(args, k, None):
            setattr(args, k, os.path.abspath(getattr(args, k)))
    if args.cmd != "schedule" and os.geteuid() != 0:
        print("runner: run it as root", file=sys.stderr)
        return 2
    if getattr(args, "code", None) is not None and not CODE_RE.match(args.code):
        print("runner: a code is 6 to 12 lowercase letters and digits", file=sys.stderr)
        return 2
    try:
        if args.cmd == "run":
            # (a bench root that holds the series' schedule runs only its
            # runs, from that file; 10b.0's fresh check, N4)
            held = os.path.join(args.root, "schedule.json")
            if os.path.exists(held):
                if args.schedule and os.path.realpath(args.schedule) != os.path.realpath(held):
                    raise RunError("this bench's runs take its own schedule, %s" % held)
                args.schedule = held
            if args.schedule:
                from_schedule(args)
            elif not (args.task and args.arm):
                raise RunError("a run takes --task and --arm, or --schedule")
        if args.cmd in ("run", "judge"):
            apply_caps(args)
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
    except (RunError, OSError, ValueError, KeyError, subprocess.SubprocessError) as e:
        print("runner: %s" % e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
