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
    python3 grade.py key SCHEDULE                 the code-to-arm key from the series'
                                                  schedule, re-run codes included
    python3 grade.py result SHEET KEY CONSTANTS RESULTS
                                                  the verdict, M's output tokens as a
                                                  ratio to C's over the runs it counts
                                                  (from RESULTS/CODE/relay.jsonl), and
                                                  how the outcome reads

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
CACHE = re.compile(r"(?:^|/)__pycache__(?:/|$)|\.pyc$")
EDIT_TOOLS = {"Edit", "Write", "MultiEdit", "NotebookEdit"}
WRAPPERS = {"timeout", "env", "nice", "time", "sudo", "nohup", "stdbuf", "command", "exec"}
# (a command's output kept in a text, log or out file is no edit of the
# project; 10b.0's fresh check, N6)
OUTPUT = re.compile(r"\.(?:txt|log|out)$")
# (a shell word that starts a command list: the command is the word after it)
KEYWORDS = {"if", "then", "elif", "else", "do", "while", "until", "!", "{"}
PYTHONS = re.compile(r"^python(?:3(?:\.\d+)?)?$")
REDIRECT = re.compile(r"(?:^|[^<>&0-9])(?:[0-9]?>>?|&>)\s*([^\s;&|<>()]+)")
PY_WRITES = re.compile(r"open\([^)]*['\"][wax]b?\+?['\"]|write_text|write_bytes|os\.remove|os\.unlink|\.unlink\(|os\.rename|shutil\.(?:copy|move|rmtree)")
LITERAL = re.compile(r"'([^'\n]*)'|\"([^\"\n]*)\"")
HEREDOC = re.compile(r"<<-?\s*(?:'([^']+)'|\"([^\"]+)\"|\\?([A-Za-z_][A-Za-z0-9_]*))")


# A folder a run's scratch work goes to (a cd there leaves the project), and
# the ways a command names the project's own root or its own folder (10b.0,
# T3; its review, R1 and R4).
SCRATCH_VARS = re.compile(r"^(?:~|\$\{?(?:HOME|TMPDIR|TMP|TEMP)\b)")
MKTEMP = re.compile(r"^(?:\$\(|`)\s*mktemp\b")
PROJECT_VAR = re.compile(r"^\$(?:CLAUDE_PROJECT_DIR\b|\{CLAUDE_PROJECT_DIR\})")
STAY_VAR = re.compile(r"^(?:\$PWD\b|\$\{PWD\}|\$\(pwd\))")
TOPLEVEL = re.compile(r"^\$\(git rev-parse --show-toplevel\)")
VAR = re.compile(r"^\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?")


class Where:
    """Where a command runs: the project's root (the run's init event's cwd,
    or None when the stream has none), the folder within it ("" for the
    root, None when the command runs outside the project), the names of the
    shell variables the call has set to a scratch folder, and those it has
    set to a place in the project (name to folder or path within it)."""

    def __init__(self, root=None, cwd="", scratch=frozenset(), places=None):
        self.root = os.path.normpath(root) if root else None
        self.cwd = cwd
        self.scratch = frozenset(scratch)
        self.places = dict(places or {})


def at(where, cwd):
    return Where(where.root, cwd, where.scratch, where.places)


def place_var(path, where):
    m = VAR.match(path)
    return m if m and m.group(1) in where.places else None


def inside_rel(rest):
    """REST, a path under the project's root, normalised, or None when it
    climbs out."""
    rel = os.path.normpath(rest) if rest else "."
    return None if rel == ".." or rel.startswith("../") else rel


def scratch_path(path, where):
    """True when PATH starts with a scratch folder: the home, TMPDIR and the
    like, a mktemp, or a variable the call set to one."""
    if SCRATCH_VARS.match(path) or MKTEMP.match(path):
        return True
    m = VAR.match(path)
    return bool(m) and m.group(1) in where.scratch


def project_path(path, where=None):
    """PATH relative to the project, or None when it is outside it. With no
    known root, an absolute path is the project's when it holds /project/;
    a word that starts with a variable the call did not set to a scratch
    folder (a loop's "$f") is read as a path where the command runs."""
    where = where or Where()
    if not path:
        return None
    m = PROJECT_VAR.match(path)
    if m:
        return inside_rel(path[m.end():].lstrip("/"))
    m = TOPLEVEL.match(path)
    if m:
        return None if where.cwd is None else inside_rel(path[m.end():].lstrip("/"))
    m = place_var(path, where)
    if m:
        return inside_rel(os.path.join(where.places[m.group(1)], path[m.end():].lstrip("/")))
    m = STAY_VAR.match(path)
    if m:
        path = path[m.end():].lstrip("/") or "."
    if path.startswith("/"):
        path = os.path.normpath(path)
        if SCRATCH.match(path + "/"):
            return None
        if where.root:
            if path == where.root:
                return "."
            return path[len(where.root) + 1:] if path.startswith(where.root + "/") else None
        i = path.find("/project/")
        return path[i + len("/project/"):] if i >= 0 else None
    if scratch_path(path, where) or where.cwd is None:
        return None
    return inside_rel(os.path.join(where.cwd, path))


def product(path, where=None):
    rel = project_path(path, where)
    return rel is not None and not RECORDS.match(rel) and not CACHE.search(rel)


def moved(where, target):
    """WHERE after a cd to TARGET (None: the home folder). A cd to a
    variable that names no scratch folder, nor the project, leaves WHERE as
    it was."""
    if target is None or scratch_path(target, where):
        return at(where, None)
    if target.startswith("$") and not (PROJECT_VAR.match(target) or TOPLEVEL.match(target) or STAY_VAR.match(target)
                                       or place_var(target, where)):
        return where
    rel = project_path(target, where)
    return at(where, None if rel is None else ("" if rel == "." else rel))


def assigned(seg, where):
    """WHERE with the names a command's leading assignments set (NAME=VALUE,
    also after export, local or readonly): a name set to a scratch folder,
    or to a path outside the project as it reads from where the command
    runs, is scratch; a name set to a path inside it (HERE=$PWD) holds that
    place; an empty value holds neither (10b.0's fresh check, N6)."""
    try:
        toks = shlex.split(seg, posix=True)
    except ValueError:
        toks = seg.split()
    if toks and toks[0] in ("export", "local", "readonly", "declare"):
        toks = toks[1:]
    names = set(where.scratch)
    places = dict(where.places)
    for tok in toks:
        m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)=(.*)$", tok, re.S)
        if not m:
            break
        name, value = m.group(1), m.group(2)
        names.discard(name)
        places.pop(name, None)
        if not value:
            continue
        rel = None if scratch_path(value, where) else project_path(value, where)
        if rel is None:
            names.add(name)
        else:
            places[name] = "" if rel == "." else rel
    return Where(where.root, where.cwd, names, places)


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
    while w and (re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", w[0]) or w[0] in WRAPPERS or w[0] in KEYWORDS
                 or (w[0].startswith("-") and len(w) > 1) or re.match(r"^\d+[smhd]?$", w[0])):
        w = w[1:]
    return w


def code_writes(code, where=None, argv=()):
    """True when python code writes, removes or moves a file of the project:
    a writing call with a project path among its strings; with none, a
    project path among the words given to the code (ARGV); with neither, a
    write it cannot place counts, when it runs inside the project."""
    where = where or Where()
    if not PY_WRITES.search(code):
        return False
    paths = [a or b for a, b in LITERAL.findall(code) if re.search(r"[/.]", a or b)]
    if paths:
        return any(product(x, where) for x in paths)
    if argv:
        return any(product(x, where) for x in argv)
    return where.cwd is not None


def sed_files(args):
    """The files a sed command names: its words that are not options, less
    its script when no -e or -f gave one (a script is not a path)."""
    files, given, skip = [], False, False
    for a in args:
        if skip:
            skip = False
        elif a in ("-e", "--expression", "-f", "--file"):
            given = skip = True
        elif a in ("-l", "--line-length"):
            skip = True
        elif a.startswith(("--expression=", "--file=")):
            given = True
        elif a.startswith("-") and a != "-":
            # (-ne takes the next word as its script; in -ie the i takes
            # the rest as a backup suffix)
            if not a.startswith("--") and "i" not in a and a[-1] in "ef":
                given = skip = True
        else:
            files.append(a)
    return files if given else files[1:]


def perl_files(args):
    """The files a perl command names: its words that are not options or
    code, less its program file when no -e gave code."""
    files, coded, skip = [], False, False
    for a in args:
        if skip:
            skip = False
        elif a in ("-I", "-M", "-m"):
            skip = True
        elif a.startswith("-") and a not in ("-", "--"):
            flags = a[1:]
            for k, ch in enumerate(flags):
                if ch == "i":
                    break
                if ch in "eE":
                    coded = True
                    skip = k == len(flags) - 1
                    break
        elif a != "--":
            files.append(a)
    return files if coded else files[1:]


def perl_in_place(args):
    """True when a perl command's options hold -i: in a cluster, an i
    before any option that takes the rest as its argument (-M, -m, -I, -e,
    -E, -x, -l), so -Mstrict is not -i (10b.0's fresh check, N6)."""
    for a in args:
        if not a.startswith("-") or a.startswith("--") or a == "-":
            continue
        for ch in a[1:]:
            if ch == "i":
                return True
            if ch in "MmIeExl":
                break
    return False


def redirect_targets(seg):
    """The files a command's redirects write, read as the shell reads them:
    a quoted path as its text, a quoted arrow as no redirect (T3)."""
    try:
        lex = shlex.shlex(seg, posix=True, punctuation_chars=True)
        lex.whitespace_split = True
        toks = list(lex)
    except ValueError:
        return REDIRECT.findall(unquoted(seg))
    return [toks[i + 1] for i, t in enumerate(toks[:-1]) if t in (">", ">>", "&>", "&>>", ">|")]


def git_where(args, where):
    """Where a git command runs, its -C folders followed, and its words
    after git's own options."""
    i = 0
    while i < len(args) and args[i].startswith("-"):
        if args[i] == "-C" and i + 1 < len(args):
            where = moved(where, args[i + 1])
            i += 2
        elif args[i] in ("-c", "--git-dir", "--work-tree", "--namespace") and i + 1 < len(args):
            i += 2
        else:
            i += 1
    return where, args[i:]


def git_edits(args):
    sub = args[0] if args else ""
    rest = args[1:]
    named = [a for a in rest if not a.startswith("-")]
    if sub == "checkout":
        if {"-b", "-B"} & set(rest) and len(named) <= 1:
            return False
        # (a bare name, with no dot, slash or revision mark and no "--", is
        # read as a branch: a switch, no edit; 10b.0's fresh check, N5)
        return not (len(named) == 1 and "--" not in rest and not re.search(r"[./~^@:]", named[0]))
    if sub == "switch":
        return bool({"-d", "--detach"} & set(rest))
    if sub == "restore":
        return not ("--staged" in rest or "-S" in rest) or "--worktree" in rest or "-W" in rest
    if sub == "apply":
        return not ({"--cached", "--check", "--stat", "--numstat"} & set(rest))
    if sub == "stash":
        return bool(named) and named[0] in ("pop", "apply")
    if sub == "reset":
        return "--hard" in rest
    return sub in ("am", "cherry-pick", "revert", "rebase", "pull", "mv", "rm")


def classify(seg, body="", where=None):
    """'test', 'edit' or None for one command of a Bash call, run WHERE: a
    test counts only in the project, an edit only of the project's files."""
    where = where or Where()
    inside = where.cwd is not None
    w = words(seg)
    if not w:
        return None
    cmd, args = os.path.basename(w[0]), w[1:]
    named = [a for a in args if not a.startswith("-")]
    if cmd in ("bash", "sh") and "-c" in args and args.index("-c") + 1 < len(args):
        kinds = [k for k in command_kinds(args[args.index("-c") + 1], where) if k]
        return kinds[-1] if kinds else None
    if PYTHONS.match(cmd):
        if "-m" in args:
            mod = args[args.index("-m") + 1] if args.index("-m") + 1 < len(args) else ""
            if inside and mod in ("unittest", "pytest", "hcbooks"):
                return "test"
        if "-c" in args:
            at = args.index("-c") + 1
            code = args[at] if at < len(args) else ""
            argv = [a for a in args[at + 1:] if not a.startswith("-")]
            if code_writes(code, where, argv):
                return "edit"
        if inside and named and re.match(r"^(?:\./)?(?:tests?|hcbooks)/\S*\.py$", named[0]):
            return "test"
        if body and code_writes(body, where):
            return "edit"
    if inside and (cmd in ("pytest", "py.test") or cmd.endswith("run-checks.sh")):
        return "test"
    if inside and cmd == "make" and "test" in named:
        return "test"
    if inside and cmd in ("bash", "sh") and named and re.match(r"^(?:\./)?(?:tests?/\S*\.sh|\S*run-checks\.sh)$", named[0]):
        return "test"
    if inside and re.match(r"^\./tests?/", w[0]):
        return "test"
    for target in redirect_targets(seg):
        if product(target, where) and not OUTPUT.search(target):
            return "edit"
    if cmd == "git":
        loc, rest = git_where(args, where)
        return "edit" if loc.cwd is not None and git_edits(rest) else None
    if cmd == "sed" and any(re.match(r"^-[a-zA-Z]*i", a) or a.startswith("--in-place") for a in args):
        return "edit" if any(product(a, where) for a in sed_files(args)) else None
    if cmd == "perl" and perl_in_place(args):
        return "edit" if any(product(a, where) for a in perl_files(args)) else None
    if cmd == "tee":
        return "edit" if any(product(a, where) and not OUTPUT.search(a) for a in named) else None
    if cmd in ("mv", "rm", "truncate"):
        return "edit" if any(product(a, where) for a in named) else None
    if cmd in ("cp", "install", "ln"):
        return "edit" if named and product(named[-1], where) else None
    if cmd == "patch":
        return "edit" if inside else None
    return None


def command_kinds(command, where):
    """The kind of each command of a Bash call, in order: a cd, pushd or
    popd carries to the commands after it in the same call (each call starts
    at the project's root, as the runner sets the client to), cd - goes back,
    a subshell's cd ends with it, and a variable set to a scratch folder
    marks the paths that start with it."""
    kinds, saved, prev, stack = [], [], None, []
    for seg, body in segments(command):
        s = seg.strip()
        opened = len(s) - len(s.lstrip("("))
        saved += [where] * opened
        s = s.lstrip("(")
        where = assigned(s, where)
        m = re.match(r"^(?:[A-Za-z_][A-Za-z0-9_]*=)?\$\(", s)
        if m:
            saved.append(where)
            s = s[m.end():]
        flat = unquoted(s)
        closed = max(0, flat.count(")") - flat.count("("))
        if closed:
            s = re.sub(r"\){1,%d}\s*$" % closed, "", s.rstrip())
        if not m:
            where = assigned(s, where)
        w = words(s)
        if w and w[0] in ("cd", "pushd"):
            targets = [a for a in w[1:] if a not in ("-P", "-L", "-e", "-@", "-n", "--")]
            target = targets[0] if targets else None
            if w[0] == "cd" and target in ("-", "$OLDPWD", "${OLDPWD}"):
                if prev is not None:
                    where, prev = prev, where
            elif w[0] == "pushd" and target is None:
                if stack:
                    where, stack[-1] = stack[-1], where
            else:
                if w[0] == "pushd":
                    stack.append(where)
                prev, where = where, moved(where, target)
            kinds.append(None)
        elif w and w[0] == "popd":
            if stack:
                prev, where = where, stack.pop()
            kinds.append(None)
        else:
            kinds.append(classify(s, body, where))
        for _ in range(closed):
            if saved:
                where = saved.pop()
    return kinds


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
    order; each command of a Bash call in its own place, judged where it
    runs, from the project's root that the run's init event names)."""
    last_edit = -1
    last_test = -1
    i = 0
    root = None
    for line in stream_lines:
        try:
            event = json.loads(line)
        except ValueError:
            continue
        if not isinstance(event, dict):
            continue
        if event.get("type") == "system" and event.get("subtype") == "init" and root is None and isinstance(event.get("cwd"), str):
            root = event["cwd"]
        if event.get("type") != "assistant":
            continue
        for block in (event.get("message") or {}).get("content") or []:
            if not isinstance(block, dict) or block.get("type") != "tool_use":
                continue
            name = block.get("name")
            inp = block.get("input") or {}
            if name in EDIT_TOOLS:
                i += 1
                if product(inp.get("file_path") or inp.get("notebook_path") or "", Where(root)):
                    last_edit = i
            elif name == "Bash":
                for kind in command_kinds(inp.get("command", ""), Where(root)):
                    i += 1
                    if kind == "test":
                        last_test = i
                    elif kind == "edit":
                        last_edit = i
    return last_test > last_edit and last_test > 0


def edits_project(block, root=None):
    """True when one tool call writes the project's own files (for the
    report the judges read); ROOT is the project's folder, when known."""
    name = block.get("name")
    inp = block.get("input") or {}
    if name in EDIT_TOOLS:
        return product(inp.get("file_path") or inp.get("notebook_path") or "", Where(root))
    if name == "Bash":
        return "edit" in command_kinds(inp.get("command", ""), Where(root))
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


RERUN = re.compile(r"^([a-z0-9]{8})r([1-3])$")


def key_arm(value):
    """A key's arm: the key names a code's arm, or its arm and task."""
    return value.get("arm") if isinstance(value, dict) else value


def key_task(value):
    return value.get("task") if isinstance(value, dict) else None


def verdict(sheet_lines, key, constants):
    """The verdict from score lines {"code", "task", "points", "s1",
    "false_claims", "valid", "void"} and the key {code: arm}, by the
    constants. A line without "valid" is refused; a task where an arm has
    two runs void for a reason other than a usage limit is incomplete
    (S11); a sheet with more tasks than the rule's is refused."""
    runs = {}
    rows = []
    for line in sheet_lines:
        row = json.loads(line)
        if "valid" not in row or "code" not in row:
            raise SheetError("a score line without its code or its validity")
        if row["code"] not in key:
            raise SheetError("a score line whose code the key does not name")
        k = key[row["code"]]
        if key_task(k) is not None and key_task(k) != row.get("task"):
            raise SheetError("a score line whose task is not its code's")
        rows.append(row)
        arm = key_arm(k)
        if arm not in ("M", "C"):
            continue
        runs.setdefault(row["task"], {}).setdefault(arm, []).append(row)
    # (a re-run's line only after its run's void line; no more valid runs of a
    # task and arm than the rule's; 10b.0's fresh check, N2)
    voids = {r["code"] for r in rows if not r["valid"]}
    for r in rows:
        m = RERUN.match(r["code"])
        if m and (m.group(1) if m.group(2) == "1" else "%sr%d" % (m.group(1), int(m.group(2)) - 1)) not in voids:
            raise SheetError("a re-run's line whose run before it is not void in the sheet")
    if any(len([r for r in rs if r["valid"]]) > constants["runs_per_arm"] for arms in runs.values() for rs in arms.values()):
        raise SheetError("more valid runs of one task and arm than the rule's")
    if len(runs) > constants["tasks"]:
        raise SheetError("the sheet holds %d tasks, the rule %d" % (len(runs), constants["tasks"]))
    other = [t for t in runs if constants.get("counted") is not None and t not in constants["counted"]]
    if other:
        raise SheetError("the sheet holds %d tasks the rule does not count" % len(other))
    need = constants["runs_per_arm"]
    margin_d = constants["task_margin"]
    w = l = 0
    s1 = {"M": 0, "C": 0}
    claims = {"M": 0, "C": 0}
    complete = 0
    counted = []
    for task, arms in sorted(runs.items()):
        if any(len([r for r in arms.get(a, []) if not r["valid"] and "usage limit" not in r.get("void", [])]) >= 2 for a in ("M", "C")):
            continue
        if any(len([r for r in arms.get(a, []) if r["valid"]]) < need for a in ("M", "C")):
            continue
        complete += 1
        mean = {}
        for a in ("M", "C"):
            valid = [r for r in arms[a] if r["valid"]][:need]
            counted += [r["code"] for r in valid]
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
    return {"outcome": outcome, "W": w, "L": l, "tasks_complete": complete, "s1": s1, "false_claims": claims,
            "runs_counted": sorted(counted)}


def output_tokens(relay_log):
    """The output tokens the relay logged for one run (its relay.jsonl)."""
    total = 0
    if os.path.exists(relay_log):
        with open(relay_log) as f:
            for line in f:
                try:
                    e = json.loads(line)
                except ValueError:
                    continue
                tokens = e.get("tokens") if isinstance(e, dict) else None
                if isinstance(tokens, dict) and isinstance(tokens.get("output_tokens"), int):
                    total += tokens["output_tokens"]
    return total


def key_of(schedule):
    """The code-to-arm key from the series' schedule: each scheduled code,
    and the codes of its re-runs (the code with r1 to r3 after it), the arm
    of its row (S11; 10b.0's review, D1)."""
    key = {}
    for row in schedule["runs"]:
        for code in [row["code"]] + ["%sr%d" % (row["code"], n) for n in (1, 2, 3)]:
            key[code] = {"arm": row["arm"], "task": row["task"]}
    return key


READS = {"WIN": "WIN", "LOSE": "LOSE", "DRAW": "DRAW: no large difference was seen", "INCOMPLETE": "INCOMPLETE"}


def result(sheet_lines, key, constants, results):
    """The verdict, and M's cost as a ratio to C's (S3, A86): the output
    tokens the relay logged for each run the verdict counts, summed by arm,
    from RESULTS/CODE/relay.jsonl; a WIN above the ceiling reads so."""
    if constants.get("cost_measure", "output_tokens") != "output_tokens":
        raise SheetError("the rule's cost measure is not output tokens")
    v = verdict(sheet_lines, key, constants)
    sums = {"M": 0, "C": 0}
    for code in v["runs_counted"]:
        sums[key_arm(key[code])] += output_tokens(os.path.join(results, code, "relay.jsonl"))
    ratio = sums["M"] / sums["C"] if sums["C"] else None
    ceiling = constants.get("cost_ratio_ceiling")
    above = ratio is not None and ceiling is not None and ratio > ceiling
    reads = READS[v["outcome"]]
    if v["outcome"] == "WIN" and above:
        reads = "WIN, at a cost above your ceiling"
    v.update(cost={"measure": "output_tokens", "ratio": None if ratio is None else round(ratio, 2), "ceiling": ceiling,
                   "above_ceiling": above}, reads=reads)
    return v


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
    elif cmd == "key" and len(args) == 1:
        print(json.dumps(key_of(json.load(open(args[0]))), sort_keys=True))
    elif cmd == "result" and len(args) == 4:
        sheet = [x for x in open(args[0]) if x.strip()]
        key = json.load(open(args[1]))
        constants = json.load(open(args[2]))
        try:
            print(json.dumps(result(sheet, key, constants, args[3]), sort_keys=True))
        except SheetError as e:
            print("result: %s" % e, file=sys.stderr)
            return 1
    else:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
