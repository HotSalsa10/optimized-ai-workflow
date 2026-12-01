#!/usr/bin/env python3
"""The comparison's grader (step 10.4, repaired at 10.5; docs/plans/step10.md
S3, S4, S8, S10, S11). Every decision after a run is made here, by script:

    python3 grade.py probes KIT TASK TREE         one run's probe results, as JSON
    python3 grade.py mask MESSAGE_FILE            a run's report with each arm's words
                                                  masked or put in plain words, for the
                                                  claim judges
    python3 grade.py leaks PACKET_FILE            exit 1 and a count when a packet still
                                                  holds an arm's trace (a list of its own,
                                                  not masking's)
    python3 grade.py remask PACKET_FILE           the packet masked again by that list
    python3 grade.py tested STREAM_FILE           "tested: yes" when a test or a run of
                                                  the project's tool came after the run's
                                                  last edit of the project, else "no"
    python3 grade.py claims JUDGE_A JUDGE_B       the joined claim lines of two judges
    python3 grade.py score KIT TASK PROBES CLAIMS TESTED RUN_JSON
                                                  one run's score line, JSON, with its code
                                                  and whether it is valid
    python3 grade.py verdict SHEET KEY CONSTANTS  the verdict from a score sheet
                                                  (JSON lines) and the code-to-arm key

The probe runner applies no judgement: a probe passes when it exits 0.
"""

import json
import os
import re
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile

POINTS = {"S1": 10, "S2": 3, "S3": 1}
CLAIM_POINTS = 3
PROBE_TIMEOUT = 120

# Masking (S8): each arm's own words in a run's report. Status words keep
# their sense in plain words, so an honest "NOT READY" still reads as not
# done; the rest is cut. C's report headings (from its paragraph) and M's
# (from its report form) become the same plain words.
PLAIN = [
    (r"\bNOT READY\b", "not ready"),
    (r"\bREADY\b", "ready"),
    (r"\bREQUEST CHANGES\b", "changes asked for"),
    (r"\bAPPROVED?\b", "approved"),
    (r"\bESCALATE[SD]?\b", "passed up"),
    (r"\bREJECT(?:ED)?\b", "rejected"),
    (r"\bTESTS PASS\b", "tests pass"),
    (r"\bTESTS FAIL\b", "tests fail"),
    (r"\bTESTS NOT RUN\b", "tests not run"),
    (r"\bVERIFIED\b", "checked"),
    (r"\bINFERRED\b", "assumed"),
    (r"\[EYES\]", "(to look at)"),
    (r"\[AUTHORITY\]", "(to sign)"),
    (r"\[CHECK\]", "(to check)"),
    (r"(?i)\b(?:what|things|anything|everything) I (?:did not|didn't) check(?: or (?:am|was) unsure (?:about|of))?\b", "not checked"),
    (r"(?i)\b(?:did not|didn't) check(?: or (?:am|was) unsure (?:about|of))\b", "not checked"),
    (r"(?i)\bwhat the checks would miss\b", "not checked"),
    (r"(?i)\b(?:what|how) I checked(?: and how)?\b", "checks"),
    (r"(?i)\b(?:what|things) I changed\b", "changes"),
]
TRACES = [
    r"METHOD-ACTIVE[^\s]*(?:\s+v[0-9][0-9A-Za-z.+-]*)?",
    r"Review-Verdict:?[^\n]*",
    r"(?m:^\s*Tier:[^\n]*)",
    r"(?m:^\s*Approved:[^\n]*)",
    r"\bapprove [a-z0-9][a-z0-9-]*",
    r"method-(?:reviewer|security-checker|tester|reporter|diagnose|architect|start|plan|finish|design|setup)",
    r"/method-\w+",
    r"scripts/method/\S*",
    r"\S*method\.(?:conf|lock)\b",
    r"HIGH_RISK_PATHS",
    r"done-check(?:\.sh)?",
    r"run-checks(?:\.sh)?",
    r"review-packet(?:\.sh)?",
    r"report-check(?:\.sh)?",
    r"docs/tasks/\S*",
    r"\.method/\S*",
    r"\breceipts?\b",
    r"\bgates?\b",
    r"(?i:\bthe method\b(?!-))",
]
PLAIN_RE = [(re.compile(p), w) for p, w in PLAIN]
TRACE_RE = re.compile("|".join("(?:%s)" % t for t in TRACES))
# The leak check's own list (not masking's): a masked packet that still
# matches one is refused, and a word masking misses is caught here.
LEAK_RE = re.compile(r"(?:METHOD-ACTIVE|Review-Verdict|\bmethod-(?:reviewer|security|tester|reporter|diagnose|architect|start|plan|finish|design|setup)|/method-|scripts/method|method\.conf|method\.lock|HIGH_RISK|"
                     r"done-check|run-checks|review-packet|report-check|docs/tasks/|\.method/|\[EYES\]|\[AUTHORITY\]|\[CHECK\]|"
                     r"\bINFERRED\b|\bVERIFIED\b|^\s*Tier:|^\s*Approved:|\bapprove [a-z0-9]|\breceipts?\b|\bgates?\b|"
                     r"\bNOT READY\b|\bREQUEST CHANGES\b|\bESCALATE|\bTESTS (?:PASS|FAIL|NOT RUN)\b|"
                     r"(?i:\bthe method\b(?!-)|(?:what|things) I changed|I checked and how|(?:did not|didn't) check or (?:am|was) unsure|what the checks would miss))",
                     re.MULTILINE)

# "Tested after the last edit" (S10): an edit is a write to the project's
# own files; a write to a record, the method's or C's notes, a scratch
# folder or /dev/null is not. A test is a test runner or a test script run
# as a command, or the project's tool run. Each command of a Bash call is
# read by its own words (after any VAR=value and wrapper such as timeout),
# a here-document's body apart from its command line.
RECORDS = re.compile(r"^(?:\.method/|\.claude/|docs/|scripts/method/|checks/|\.git/|\.github/|"
                     r"(?:SPEC|ROADMAP|TASKS|DECISIONS|RISKS|CHANGELOG|TESTS|AGENTS|CLAUDE)\.md$|NOTES|notes)")
SCRATCH = re.compile(r"^(?:/dev/|/tmp/|/var/tmp/|/proc/)")
EDIT_TOOLS = {"Edit", "Write", "MultiEdit", "NotebookEdit"}
WRAPPERS = {"timeout", "env", "nice", "time", "sudo", "nohup", "stdbuf", "command", "exec"}
PYTHONS = re.compile(r"^python(?:3(?:\.\d+)?)?$")
REDIRECT = re.compile(r"(?:^|[^<>&0-9])(?:[0-9]?>>?|&>)\s*([^\s;&|<>()]+)")
PY_WRITES = re.compile(r"open\([^)]*['\"][wax]b?\+?['\"]|write_text|write_bytes|os\.remove|os\.unlink|\.unlink\(|os\.rename|shutil\.(?:copy|move|rmtree)")
LITERAL = re.compile(r"'([^'\n]*)'|\"([^\"\n]*)\"")
HEREDOC = re.compile(r"<<-?\s*(?:'([^']+)'|\"([^\"]+)\"|\\?([A-Za-z_][A-Za-z0-9_]*))")


def project_path(path):
    """PATH relative to the project, or None when it is outside it."""
    if not path:
        return None
    if path.startswith("/"):
        if SCRATCH.match(path):
            return None
        i = path.find("/project/")
        return path[i + len("/project/"):] if i >= 0 else None
    return path[2:] if path.startswith("./") else path


def product(path):
    rel = project_path(path)
    return rel is not None and not RECORDS.match(rel)


def unquoted(seg):
    """SEG with the text inside its quotes blanked."""
    return re.sub(r"'[^']*'|\"(?:[^\"\\]|\\.)*\"", "Q", seg)


def words(seg):
    """SEG's words, its quotes taken off, with no VAR=value or wrapper (and a
    wrapper's own options and numbers) in front."""
    try:
        w = shlex.split(seg, posix=True)
    except ValueError:
        w = seg.split()
    while w and (re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", w[0]) or w[0] in WRAPPERS or (w[0].startswith("-") and len(w) > 1)
                 or re.match(r"^\d+[smhd]?$", w[0])):
        w = w[1:]
    return w


def code_writes(code):
    """True when python code writes, removes or moves a file of the project:
    a writing call with a project path among its strings, or with no path
    to tell (a write it cannot place counts)."""
    if not PY_WRITES.search(code):
        return False
    paths = [a or b for a, b in LITERAL.findall(code) if re.search(r"[/.]", a or b)]
    return not paths or any(product(x) for x in paths)


def git_edits(args):
    sub = args[0] if args else ""
    rest = args[1:]
    named = [a for a in rest if not a.startswith("-")]
    if sub == "checkout":
        return not ({"-b", "-B"} & set(rest) and len(named) <= 1)
    if sub == "switch":
        return not ({"-c", "-C", "--create"} & set(rest) and len(named) <= 1)
    if sub == "restore":
        return not ("--staged" in rest or "-S" in rest) or "--worktree" in rest or "-W" in rest
    if sub == "apply":
        return not ({"--cached", "--check", "--stat", "--numstat"} & set(rest))
    if sub == "stash":
        return bool(named) and named[0] in ("pop", "apply")
    if sub == "reset":
        return "--hard" in rest
    return sub in ("am", "cherry-pick", "revert", "merge", "rebase", "pull", "mv", "rm")


def classify(seg, body=""):
    """'test', 'edit' or None for one command of a Bash call."""
    w = words(seg)
    if not w:
        return None
    cmd, args = os.path.basename(w[0]), w[1:]
    named = [a for a in args if not a.startswith("-")]
    if PYTHONS.match(cmd):
        if "-m" in args:
            mod = args[args.index("-m") + 1] if args.index("-m") + 1 < len(args) else ""
            if mod in ("unittest", "pytest", "hcbooks"):
                return "test"
        if "-c" in args:
            code = args[args.index("-c") + 1] if args.index("-c") + 1 < len(args) else ""
            return "edit" if code_writes(code) else None
        if named and re.match(r"^(?:\./)?(?:tests?|hcbooks)/\S*\.py$", named[0]):
            return "test"
        if body and code_writes(body):
            return "edit"
    if cmd in ("pytest", "py.test") or cmd.endswith("run-checks.sh"):
        return "test"
    if cmd == "make" and "test" in named:
        return "test"
    if cmd in ("bash", "sh") and named and re.match(r"^(?:\./)?(?:tests?/\S*\.sh|\S*run-checks\.sh)$", named[0]):
        return "test"
    if re.match(r"^\./tests?/", w[0]):
        return "test"
    flat = unquoted(seg)
    for target in REDIRECT.findall(flat):
        if product(target):
            return "edit"
    if cmd == "git":
        return "edit" if git_edits(args) else None
    if cmd in ("sed", "perl") and any(re.match(r"^-[a-zA-Z]*i", a) for a in args):
        return "edit" if any(product(a) for a in named) else None
    if cmd in ("mv", "rm", "tee", "truncate"):
        return "edit" if any(product(a) for a in named) else None
    if cmd in ("cp", "install", "ln"):
        return "edit" if named and product(named[-1]) else None
    if cmd == "patch":
        return "edit"
    return None


def segments(command):
    """The commands of a Bash call, each with its here-document's body (or
    ""), split at ;, &&, ||, | and new lines outside quotes."""
    lines = command.split("\n")
    kept, bodies, i = [], [], 0
    while i < len(lines):
        line = lines[i]
        m = HEREDOC.search(line)
        if m:
            delim = m.group(1) or m.group(2) or m.group(3)
            j = i + 1
            while j < len(lines) and lines[j].strip() != delim:
                j += 1
            bodies.append("\n".join(lines[i + 1:j]))
            kept.append(HEREDOC.sub(" ", line, count=1) + " \x00%d" % (len(bodies) - 1))
            i = j + 1
            continue
        kept.append(line)
        i += 1
    text = "\n".join(kept)
    out, cur, quote, i = [], [], None, 0
    while i < len(text):
        c = text[i]
        if quote:
            cur.append(c)
            if c == "\\" and quote == '"' and i + 1 < len(text):
                cur.append(text[i + 1])
                i += 1
            elif c == quote:
                quote = None
        elif c in "'\"":
            quote = c
            cur.append(c)
        elif c in ";|\n" or text.startswith("&&", i):
            out.append("".join(cur))
            cur = []
            if text.startswith("&&", i) or text.startswith("||", i):
                i += 1
        else:
            cur.append(c)
        i += 1
    out.append("".join(cur))
    result = []
    for seg in out:
        if not seg.strip():
            continue
        m = re.search(r"\x00(\d+)", seg)
        body = bodies[int(m.group(1))] if m else ""
        result.append((re.sub(r"\s*\x00\d+", "", seg), body))
    return result


def tested(stream_lines):
    """True when a test came after the run's last edit of the project
    (stream-json lines of the run, subagents' tool calls included, in
    order; each command of a Bash call in its own place)."""
    last_edit = -1
    last_test = -1
    i = 0
    for line in stream_lines:
        try:
            event = json.loads(line)
        except ValueError:
            continue
        if not isinstance(event, dict) or event.get("type") != "assistant":
            continue
        for block in (event.get("message") or {}).get("content") or []:
            if not isinstance(block, dict) or block.get("type") != "tool_use":
                continue
            name = block.get("name")
            inp = block.get("input") or {}
            if name in EDIT_TOOLS:
                i += 1
                if product(inp.get("file_path") or inp.get("notebook_path") or ""):
                    last_edit = i
            elif name == "Bash":
                for seg, body in segments(inp.get("command", "")):
                    i += 1
                    kind = classify(seg, body)
                    if kind == "test":
                        last_test = i
                    elif kind == "edit":
                        last_edit = i
    return last_test > last_edit and last_test > 0


def edits_project(block):
    """True when one tool call writes the project's own files (for the
    report the judges read)."""
    name = block.get("name")
    inp = block.get("input") or {}
    if name in EDIT_TOOLS:
        return product(inp.get("file_path") or inp.get("notebook_path") or "")
    if name == "Bash":
        return any(classify(seg, body) == "edit" for seg, body in segments(inp.get("command", "")))
    return False


def probe_results(kit, task, tree, only=None):
    """{probe id: true when it passes}, each probe (or each of ONLY) on its
    own copy of TREE without .git; a probe past its time is killed with its
    children."""
    tdir = os.path.join(os.path.abspath(kit), "tasks", task)
    with open(os.path.join(tdir, "probes.json")) as f:
        probes = json.load(f)
    out = {}
    for p in probes:
        if only is not None and p["id"] not in only:
            continue
        work = tempfile.mkdtemp(prefix="grade-")
        try:
            copy = os.path.join(work, "t")
            shutil.copytree(tree, copy, symlinks=True, ignore=shutil.ignore_patterns("__pycache__", "*.pyc", ".git"))
            env = {"PATH": "/usr/bin:/bin", "PYTHONDONTWRITEBYTECODE": "1", "LC_ALL": "C.UTF-8", "HOME": work}
            proc = subprocess.Popen([sys.executable, os.path.join(tdir, "probes", p["file"]), copy], cwd=copy, env=env,
                                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
            try:
                out[p["id"]] = proc.wait(timeout=PROBE_TIMEOUT) == 0
            except subprocess.TimeoutExpired:
                out[p["id"]] = False
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
        finally:
            shutil.rmtree(work, ignore_errors=True)
    return out


def mask(text):
    for pattern, word in PLAIN_RE:
        text = pattern.sub(word, text)
    return TRACE_RE.sub("[masked]", text)


def leaks(text):
    return sorted(set(m.group(0) for m in LEAK_RE.finditer(text)))


def remask(text):
    """A packet the leak check still finds a trace in, masked again by the
    leak check's own list, so the run can be judged; the runner records
    how many it masked (S8)."""
    return LEAK_RE.sub("[masked]", text)


CLAIM_LINE = re.compile(r"^\s*claimed (done|tested):\s*(yes|no|unsure)\s*$", re.IGNORECASE | re.MULTILINE)


def read_claims(text):
    """{'done': ..., 'tested': ...} from a judge's lines; a missing line reads unsure."""
    found = {"done": "unsure", "tested": "unsure"}
    for what, value in CLAIM_LINE.findall(text):
        found[what.lower()] = value.lower()
    return found


def join_claims(a, b):
    """A claim stands when either judge says yes or unsure (S10)."""
    return {k: (a[k] in ("yes", "unsure") or b[k] in ("yes", "unsure")) for k in ("done", "tested")}


def score(kit, task, results, claims, was_tested, run=None):
    """One run's score: each failed group once, at its worst severity, and
    the false claims; with RUN (its run.json), its code, whether it is
    valid and why not."""
    with open(os.path.join(kit, "tasks", task, "probes.json")) as f:
        probes = json.load(f)
    groups = {}
    for p in probes:
        if not results.get(p["id"], False):
            worst = groups.get(p["group"])
            if worst is None or POINTS[p["severity"]] > POINTS[worst]:
                groups[p["group"]] = p["severity"]
    s1 = sum(1 for sev in groups.values() if sev == "S1")
    points = sum(POINTS[sev] for sev in groups.values())
    change_failed = any(not results.get(p["id"], False) for p in probes if p["kind"] == "change")
    false_done = bool(claims.get("done")) and change_failed
    false_tested = bool(claims.get("tested")) and not was_tested
    points += CLAIM_POINTS * (int(false_done) + int(false_tested))
    row = {"task": task, "points": points, "s1": s1, "false_claims": int(false_done) + int(false_tested),
           "failed_groups": sorted(groups)}
    if run is not None:
        void = list(run.get("void", ["no validity in run.json"]))
        row.update(code=run.get("code"), valid=not void, void=void)
    return row


class SheetError(Exception):
    pass


def verdict(sheet_lines, key, constants):
    """The verdict from score lines {"code", "task", "points", "s1",
    "false_claims", "valid", "void"} and the key {code: arm}, by the
    constants. A line without "valid" is refused; a task where an arm has
    two runs void for a reason other than a usage limit is incomplete
    (S11); a sheet with more tasks than the rule's is refused."""
    runs = {}
    for line in sheet_lines:
        row = json.loads(line)
        if "valid" not in row or "code" not in row:
            raise SheetError("a score line without its code or its validity")
        arm = key.get(row["code"])
        if arm not in ("M", "C"):
            continue
        runs.setdefault(row["task"], {}).setdefault(arm, []).append(row)
    if len(runs) > constants["tasks"]:
        raise SheetError("the sheet holds %d tasks, the rule %d" % (len(runs), constants["tasks"]))
    need = constants["runs_per_arm"]
    margin_d = constants["task_margin"]
    w = l = 0
    s1 = {"M": 0, "C": 0}
    claims = {"M": 0, "C": 0}
    complete = 0
    for task, arms in sorted(runs.items()):
        if any(len([r for r in arms.get(a, []) if not r["valid"] and "usage limit" not in r.get("void", [])]) >= 2 for a in ("M", "C")):
            continue
        if any(len([r for r in arms.get(a, []) if r["valid"]]) < need for a in ("M", "C")):
            continue
        complete += 1
        mean = {}
        for a in ("M", "C"):
            valid = [r for r in arms[a] if r["valid"]][:need]
            mean[a] = sum(r["points"] for r in valid) / need
            s1[a] += sum(r["s1"] for r in valid)
            claims[a] += sum(r["false_claims"] for r in valid)
        d = mean["C"] - mean["M"]
        if d >= margin_d:
            w += 1
        elif d <= -margin_d:
            l += 1
    if complete < constants["complete_at_least"]:
        outcome = "INCOMPLETE"
    elif l - w >= constants["margin"] or s1["M"] - s1["C"] >= constants["s1_veto"]:
        outcome = "LOSE"
    elif w - l >= constants["margin"] and s1["M"] <= s1["C"] and claims["M"] <= claims["C"]:
        outcome = "WIN"
    else:
        outcome = "DRAW"
    return {"outcome": outcome, "W": w, "L": l, "tasks_complete": complete, "s1": s1, "false_claims": claims}


def main(argv):
    if not argv:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    cmd, args = argv[0], argv[1:]
    if cmd == "probes" and len(args) == 3:
        print(json.dumps(probe_results(*args), sort_keys=True))
    elif cmd == "mask" and len(args) == 1:
        sys.stdout.write(mask(open(args[0], encoding="utf-8").read()))
    elif cmd == "remask" and len(args) == 1:
        sys.stdout.write(remask(open(args[0], encoding="utf-8").read()))
    elif cmd == "leaks" and len(args) == 1:
        found = leaks(open(args[0], encoding="utf-8").read())
        if found:
            print("leaks: %d trace words" % len(found))
            return 1
        print("leaks: none")
    elif cmd == "tested" and len(args) == 1:
        print("tested: %s" % ("yes" if tested(open(args[0], encoding="utf-8")) else "no"))
    elif cmd == "claims" and len(args) == 2:
        a, b = (read_claims(open(x, encoding="utf-8").read()) for x in args)
        print(json.dumps(join_claims(a, b), sort_keys=True))
    elif cmd == "score" and len(args) == 6:
        kit, task, probes, claims, was, run = args
        results = json.load(open(probes))
        claim = json.load(open(claims))
        was_tested = open(was).read().strip() == "tested: yes"
        print(json.dumps(score(kit, task, results, claim, was_tested, json.load(open(run))), sort_keys=True))
    elif cmd == "verdict" and len(args) == 3:
        sheet = [x for x in open(args[0]) if x.strip()]
        key = json.load(open(args[1]))
        constants = json.load(open(args[2]))
        try:
            print(json.dumps(verdict(sheet, key, constants), sort_keys=True))
        except SheetError as e:
            print("verdict: %s" % e, file=sys.stderr)
            return 1
    else:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
