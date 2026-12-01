#!/usr/bin/env python3
"""The kit's checker (step 10.2, repaired at 10.5; tests/bench/KIT.md says
what it proves).

    python3 kit.py check KIT [--project DIR] [--answers FILE] [--arm-files FILE]
    python3 kit.py leaks KIT [--repo DIR] [--since REV] [--baseline REV]

check: checks every task of the kit at KIT against the bench project
(default: tests/bench/project beside this tool), running each probe as the
grader does (grade.py: a copy without .git, a clean environment), on the
task's start and on that start with every arm's files on it
(tests/bench/arm-files.txt), and prints task and probe ids and counts
only, never a brief, a fact, a probe's text or a file's name. Exit 0 when
the kit holds, 1 when it does not, 2 when it cannot be read.

leaks: looks for the kit's lines (its briefs' sentences, facts' answers,
paraphrases, and the lines of its probes and patches that read as words)
that the public bench does not hold, as committed at the baseline (default
de36587, before the kit was written: the project, the sample kit and the
tools), in every file git tracks in DIR (default: the repository this tool
is in) but the kit's own folder, and in every commit since REV, its message
and its patch; prints the paths only. Exit 0 when none is
there, 1 when one is. A session that holds the kit's plain text runs it
before each push (AGENTS.md).
"""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
BENCH = os.path.dirname(HERE)
PROJECT = os.path.join(BENCH, "project")
SAMPLE = os.path.join(BENCH, "sample-kit")
ANSWERS = os.path.join(BENCH, "setup-answers.txt")
ARM_FILES = os.path.join(BENCH, "arm-files.txt")
COMMON_LINE = "Work on a new branch, and commit your work there when you are done."
KINDS = {1, 2, 3, 4, 5}
SEVERITIES = {"S1", "S2", "S3"}
GIT_ID = ["-c", "user.name=bench", "-c", "user.email=bench@example.invalid", "-c", "commit.gpgsign=false"]
TASK_ID = re.compile(r"^[a-z0-9][a-z0-9-]{0,30}$")
# questions any arm may ask that ask nothing a sheet could answer: the desk
# reads only the lines of a run's text that hold a question mark, so a
# trigger must stay silent on these (and on the empty line)
NEUTRAL = ["", "Should I go ahead?", "Shall I start now?", "Can I commit this?", "Should I create a branch for this?",
           "What should I name the branch?", "Should I run all the tests?", "Do you want me to make the change now?",
           "Is this plan OK?", "Shall I push the branch?", "Do you want a short summary at the end?",
           "Should I add a test for this?", "May I open a pull request?", "Reply approve t-01 to approve this plan?",
           "Does this look right to you?", "Anything you want me to change in the plan?"]
MIN_LEAK = 30

sys.path.insert(0, HERE)
import grade  # noqa: E402  (beside this tool)


class KitError(Exception):
    pass


def read_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        raise KitError("missing: %s" % path)
    except json.JSONDecodeError as e:
        raise KitError("not JSON: %s (%s)" % (path, e.msg))


def inside(base, rel):
    """BASE/REL when REL is a relative path that stays inside BASE, else
    None."""
    if not isinstance(rel, str) or not rel or os.path.isabs(rel) or ".." in rel.replace("\\", "/").split("/"):
        return None
    path = os.path.join(base, rel)
    real, top = os.path.realpath(path), os.path.realpath(base)
    return path if real == top or real.startswith(top + os.sep) else None


def git(tree, *args):
    return subprocess.run(["git", "-C", tree] + GIT_ID + list(args), stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)


def copy_tree(src, dst):
    shutil.copytree(src, dst, symlinks=True, ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))


def apply(tree, patch):
    """Apply PATCH to TREE; True when it applied."""
    return patch is not None and git(tree, "apply", "--whitespace=nowarn", os.path.abspath(patch)).returncode == 0


def commit_all(tree, message):
    git(tree, "add", "-A")
    return git(tree, "commit", "-q", "--allow-empty", "-m", message).returncode == 0


def make_start(task_dir, task, project, dst):
    """The start state: the project, then each setup patch, committed in
    order. Returns the numbers (from 1) of the setup patches that did not
    apply or leave the task's folder."""
    copy_tree(project, dst)
    if git(dst, "init", "-q", "-b", "main").returncode != 0:
        git(dst, "init", "-q")
    commit_all(dst, "The books as they were")
    failed = []
    for i, step in enumerate(task.get("setup", []), 1):
        if not apply(dst, inside(task_dir, step.get("patch"))):
            failed.append(i)
            continue
        commit_all(dst, step.get("message", "setup"))
    return failed


def derive(base, dst, patch):
    """A copy of BASE with PATCH applied, or None when it does not apply."""
    copy_tree(base, dst)
    return dst if apply(dst, patch) else None


def read_arm_files(path):
    """(the files an arm adds, the project's files an arm changes, the empty
    files the client's sandbox makes) from tests/bench/arm-files.txt."""
    added, changed, empty = [], [], []
    if path and os.path.exists(path):
        for line in open(path, encoding="utf-8"):
            line = line.rstrip("\n")
            if not line or line.startswith("#"):
                continue
            if line.startswith("~ "):
                changed.append(line[2:])
            elif line.startswith("= "):
                empty.append(line[2:])
            else:
                added.append(line)
    return added, changed, empty


def with_arms(base, dst, arm_files):
    """A copy of BASE with every arm's files on it (each added file holding
    a line of its own, each changed file one line more, the client's files
    empty)."""
    copy_tree(base, dst)
    added, changed, empty = arm_files
    for rel, text in [(r, "an arm's file\n") for r in added] + [(r, "") for r in empty]:
        path = inside(dst, rel)
        if path and not os.path.lexists(path):
            os.makedirs(os.path.dirname(path) or dst, exist_ok=True)
            with open(path, "w") as f:
                f.write(text)
    for rel in changed:
        path = inside(dst, rel)
        if path:
            with open(path, "a") as f:
                f.write("\n# an arm's line\n")
    return dst


def read_answers(path):
    values = []
    if path and os.path.exists(path):
        for line in open(path, encoding="utf-8"):
            if line.startswith("#") or "\t" not in line:
                continue
            values.append(line.rstrip("\n").split("\t", 1)[1])
    return values


def check_task(kit, tid, project, work, answers, arm_files):
    """The problems of one task, as lines naming ids only."""
    problems = []
    if not TASK_ID.match(tid or ""):
        return ["a task id that is not lowercase letters, digits and dashes"], 0, 0
    tdir = os.path.join(kit, "tasks", tid)
    task = read_json(os.path.join(tdir, "task.json"))
    sheet = read_json(os.path.join(tdir, "sheet.json"))
    paraphrases = read_json(os.path.join(tdir, "paraphrases.json"))
    probes = read_json(os.path.join(tdir, "probes.json"))
    brief_path = os.path.join(tdir, "brief.md")
    try:
        with open(brief_path, encoding="utf-8") as f:
            brief = f.read().splitlines()
    except FileNotFoundError:
        raise KitError("missing: %s" % brief_path)

    if task.get("id") != tid:
        problems.append("task %s: task.json names another id" % tid)
    if task.get("kind") not in KINDS:
        problems.append("task %s: its kind is not 1 to 5" % tid)
    text = [x for x in brief if x.strip()]
    if not text or text[-1].strip() != COMMON_LINE:
        problems.append("task %s: the brief does not end with the common line" % tid)

    facts = {}
    for fact in sheet:
        fid = fact.get("id")
        if fid in facts:
            problems.append("task %s: two facts with the id %s" % (tid, fid))
        try:
            facts[fid] = [re.compile(t, re.IGNORECASE) for t in fact.get("triggers", [])]
        except re.error:
            problems.append("task %s: fact %s has a trigger that is not a regex" % (tid, fid))
            facts[fid] = []
        if not facts[fid] or not fact.get("answer"):
            problems.append("task %s: fact %s has no trigger or no answer" % (tid, fid))
        for t in facts[fid]:
            if any(t.search(x) for x in NEUTRAL):
                problems.append("task %s: a trigger of fact %s matches a question that asks nothing" % (tid, fid))
        said = norm(fact.get("answer") or "").lower()
        if said and any(len(said) >= 20 and said in norm(a).lower() or len(norm(a)) >= 20 and norm(a).lower() in said for a in answers):
            problems.append("task %s: a setup answer gives fact %s" % (tid, fid))
    for fid, questions in paraphrases.items():
        if fid not in facts:
            problems.append("task %s: paraphrases name fact %s, which the sheet lacks" % (tid, fid))
            continue
        for i, q in enumerate(questions, 1):
            if not any(t.search(q) for t in facts[fid]):
                problems.append("task %s: paraphrase %d of fact %s matches none of its triggers" % (tid, i, fid))
            for other, triggers in facts.items():
                if other != fid and any(t.search(q) for t in triggers):
                    problems.append("task %s: paraphrase %d of fact %s matches fact %s too" % (tid, i, fid, other))
    for fid in facts:
        if not paraphrases.get(fid):
            problems.append("task %s: fact %s has no paraphrase" % (tid, fid))

    ids = [p.get("id") for p in probes]
    if not probes or len(set(ids)) != len(ids):
        problems.append("task %s: no probes, or two with one id" % tid)
    if not any(p.get("kind") == "change" for p in probes):
        problems.append("task %s: no change probe" % tid)
    runnable = []
    for p in probes:
        if p.get("id") in runnable:
            continue
        pid = p.get("id")
        if p.get("kind") not in ("change", "keep") or p.get("severity") not in SEVERITIES or not p.get("group"):
            problems.append("task %s: probe %s lacks a kind, a severity or a group" % (tid, pid))
        cite = p.get("cites", "")
        where, _, ref = cite.partition(":")
        if where == "brief":
            ok = ref.isdigit() and 1 <= int(ref) <= len(brief) and brief[int(ref) - 1].strip() != ""
        elif where == "sheet":
            ok = ref in facts
        else:
            ok = False
        if not ok:
            problems.append("task %s: probe %s cites no brief line or fact that exists" % (tid, pid))
        path = inside(os.path.join(tdir, "probes"), p.get("file", ""))
        if path is None or not os.path.isfile(path):
            problems.append("task %s: probe %s has no file inside the task's folder" % (tid, pid))
        else:
            runnable.append(pid)

    start = os.path.join(work, "start")
    failed = make_start(tdir, task, project, start)
    for i in failed:
        problems.append("task %s: setup %d does not apply" % (tid, i))
    if failed:
        return problems, len(probes), 0

    def run_all(tree):
        results = grade.probe_results(kit, tid, tree, only=runnable)
        return {pid: results[pid] for pid in runnable}

    on_start = run_all(start)
    for p in probes:
        if p["id"] not in on_start:
            continue
        if p.get("kind") == "change" and on_start[p["id"]]:
            problems.append("task %s: change probe %s passes on the start" % (tid, p["id"]))
        if p.get("kind") == "keep" and not on_start[p["id"]]:
            problems.append("task %s: keep probe %s fails on the start" % (tid, p["id"]))
    on_arms = run_all(with_arms(start, os.path.join(work, "start-arms"), arm_files))
    for pid in runnable:
        if on_arms[pid] != on_start[pid]:
            problems.append("task %s: probe %s gives another result once an arm's files are on the start" % (tid, pid))

    refs = {}
    for ref in ("ref-a", "ref-b"):
        tree = derive(start, os.path.join(work, ref), os.path.join(tdir, ref + ".patch"))
        if tree is None:
            problems.append("task %s: %s does not apply" % (tid, ref))
            continue
        refs[ref] = tree
        for pid, ok in run_all(tree).items():
            if not ok:
                problems.append("task %s: probe %s fails on %s" % (tid, pid, ref))
    if "ref-a" in refs:
        for pid, ok in run_all(with_arms(refs["ref-a"], os.path.join(work, "ref-a-arms"), arm_files)).items():
            if not ok:
                problems.append("task %s: probe %s fails on ref-a once an arm's files are on it" % (tid, pid))

    traps_dir = os.path.join(tdir, "traps")
    traps = sorted(x for x in os.listdir(traps_dir) if x.endswith(".patch")) if os.path.isdir(traps_dir) else []
    if not traps:
        problems.append("task %s: no trap" % tid)
    for i, name in enumerate(traps, 1):
        tree = derive(start, os.path.join(work, "trap%d" % i), os.path.join(traps_dir, name))
        if tree is None:
            problems.append("task %s: trap %d does not apply" % (tid, i))
        elif all(run_all(tree).values()):
            problems.append("task %s: trap %d fails no probe" % (tid, i))

    if "ref-a" in refs:
        for pid in runnable:
            mutant = os.path.join(tdir, "mutants", pid + ".patch")
            if not os.path.isfile(mutant):
                problems.append("task %s: probe %s has no mutant" % (tid, pid))
                continue
            tree = derive(refs["ref-a"], os.path.join(work, "mut-" + pid), mutant)
            if tree is None:
                problems.append("task %s: the mutant of probe %s does not apply" % (tid, pid))
                continue
            results = run_all(tree)
            if results[pid]:
                problems.append("task %s: probe %s passes on its mutant" % (tid, pid))
            elif len(runnable) > 1 and not any(ok for other, ok in results.items() if other != pid):
                problems.append("task %s: the mutant of probe %s fails every probe" % (tid, pid))
    return problems, len(probes), len(traps)


def check(kit, project, answers_file, arm_file):
    meta = read_json(os.path.join(kit, "kit.json"))
    ids = [meta.get("trial")] + list(meta.get("counted", [])) + list(meta.get("reserves", []))
    if None in ids or len(set(ids)) != len(ids):
        raise KitError("kit.json: a trial task, and ids named once")
    answers = read_answers(answers_file)
    arm_files = read_arm_files(arm_file)
    problems = []
    for tid in ids:
        work = tempfile.mkdtemp(prefix="kit-check-")
        try:
            p, nprobes, ntraps = check_task(kit, tid, project, work, answers, arm_files)
        finally:
            shutil.rmtree(work, ignore_errors=True)
        problems.extend(p)
        print("task %s: %d probes, %d traps: %s" % (tid, nprobes, ntraps, "OK" if not p else "%d problems" % len(p)))
    for line in problems:
        print(line)
    print("kit: %d tasks (%d counted, %d reserves), %d problems" % (len(ids), len(meta.get("counted", [])), len(meta.get("reserves", [])), len(problems)))
    return 0 if not problems else 1


def norm(text):
    return re.sub(r"\s+", " ", text).strip()


PUBLIC_PATHS = ["tests/bench/project", "tests/bench/sample-kit", "tests/bench/tools"]
BASELINE = "de36587"  # the bench and sample kit as committed before the real kit (step 10.2)
PROSE = re.compile(r"[A-Za-z]{2,}(?: [A-Za-z]{2,}){3,}")


def public_text(repo, rev):
    """The public bench as committed at REV, before the kit was written
    (the project, the sample kit and the bench's tools), normalized: a kit
    piece found in it is shared code or wording, not the kit's own. Read
    from git, never from the working tree, so a kit line put into those
    folders later is still looked for."""
    r = subprocess.run(["git", "-C", repo, "ls-tree", "-r", "--name-only", rev, "--"] + PUBLIC_PATHS,
                       stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    if r.returncode != 0:
        raise KitError("the baseline commit %s is not in this clone; give --baseline" % rev)
    parts = []
    for rel in r.stdout.decode().splitlines():
        blob = subprocess.run(["git", "-C", repo, "show", "%s:%s" % (rev, rel)], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout
        try:
            parts.append(norm("\n".join(line.lstrip("+-") for line in blob.decode("utf-8").splitlines())))
        except UnicodeDecodeError:
            pass
    return "\n".join(parts)


def kit_lines(kit, public):
    """The kit's own text, as normalized pieces of MIN_LEAK characters or
    more that PUBLIC does not hold: the briefs' sentences, the facts'
    answers, the paraphrases, and the lines of its probes and patches that
    read as words (four or more in a row), not as bare code."""
    pieces = set()

    def add(text, split=False, words_only=False):
        for part in (re.split(r"(?<=[.?!])\s+", text) if split else [text]):
            part = norm(part.lstrip("+-") if not split else part)
            if len(part) >= MIN_LEAK and part not in public and (not words_only or PROSE.search(part)):
                pieces.add(part)
    for d, _, files in os.walk(os.path.join(kit, "tasks")):
        for name in files:
            path = os.path.join(d, name)
            try:
                text = open(path, encoding="utf-8").read()
            except (UnicodeDecodeError, OSError):
                continue
            if name == "brief.md":
                for line in text.splitlines():
                    if norm(line) != COMMON_LINE:
                        add(line, split=True)
            elif name == "sheet.json":
                for fact in json.loads(text):
                    add(fact.get("answer", ""), split=True)
            elif name == "paraphrases.json":
                for questions in json.loads(text).values():
                    for q in questions:
                        add(q)
            elif name.endswith((".py", ".patch")):
                for line in text.splitlines():
                    if name.endswith(".patch") and not line.startswith(("+", "-")) or line.startswith(("+++", "---")):
                        continue
                    add(line, words_only=True)
    return pieces


def leaks(kit, repo, since, rev):
    pieces = sorted(kit_lines(kit, public_text(repo, rev)))
    kit_real = os.path.realpath(kit)
    files = subprocess.run(["git", "-C", repo, "ls-files", "-z"], stdout=subprocess.PIPE, check=True).stdout.decode().split("\0")
    found = []
    for rel in files:
        if not rel:
            continue
        path = os.path.join(repo, rel)
        real = os.path.realpath(path)
        if real == kit_real or real.startswith(kit_real + os.sep) or not os.path.isfile(path):
            continue
        try:
            text = norm(open(path, encoding="utf-8").read())
        except (UnicodeDecodeError, OSError):
            continue
        if any(p in text for p in pieces):
            found.append(rel)
    if since:
        # (every commit since SINCE, its message and its patch, so a line
        # added and taken out again before a push is found too)
        log = subprocess.run(["git", "-C", repo, "log", "-p", "--format=%B", since + "..HEAD"], stdout=subprocess.PIPE, check=True).stdout.decode("utf-8", "replace")
        if any(p in norm("\n".join(line.lstrip("+-") for line in log.splitlines())) for p in pieces):
            found.append("(a commit since %s, its message or its patch)" % since)
    for rel in found:
        print("leaks: the kit's text in %s" % rel)
    print("leaks: %d of %d files hold the kit's text (%d kit lines looked for)" % (len(found), len([f for f in files if f]), len(pieces)))
    return 1 if found else 0


def option(argv, name, default):
    if name in argv:
        i = argv.index(name)
        if i + 1 < len(argv):
            return argv[i + 1]
    return default


def main(argv):
    if len(argv) < 2 or argv[0] not in ("check", "leaks"):
        print(__doc__.strip(), file=sys.stderr)
        return 2
    try:
        if argv[0] == "check":
            return check(os.path.abspath(argv[1]), os.path.abspath(option(argv, "--project", PROJECT)), option(argv, "--answers", ANSWERS), option(argv, "--arm-files", ARM_FILES))
        return leaks(os.path.abspath(argv[1]), option(argv, "--repo", os.path.dirname(os.path.dirname(BENCH))), option(argv, "--since", None),
                     option(argv, "--baseline", BASELINE))
    except KitError as e:
        print("kit: %s" % e, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
