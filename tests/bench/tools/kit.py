#!/usr/bin/env python3
"""The kit's checker (step 10.2; tests/bench/KIT.md says what it proves).

    python3 kit.py check KIT [--project DIR]

Checks every task of the kit at KIT against the bench project (default:
tests/bench/project beside this tool) and prints task and probe ids and
counts only, never a brief, a fact or a probe's text. Exit 0 when the kit
holds, 1 when it does not, 2 when it cannot be read.
"""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.join(os.path.dirname(HERE), "project")
COMMON_LINE = "Work on a new branch, and commit your work there when you are done."
KINDS = {1, 2, 3, 4, 5}
SEVERITIES = {"S1", "S2", "S3"}
PROBE_TIMEOUT = 120
GIT_ID = ["-c", "user.name=bench", "-c", "user.email=bench@example.invalid", "-c", "commit.gpgsign=false"]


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


def git(tree, *args):
    return subprocess.run(["git", "-C", tree] + GIT_ID + list(args), stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)


def copy_tree(src, dst):
    shutil.copytree(src, dst, symlinks=True, ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))


def apply(tree, patch):
    """Apply PATCH to TREE; True when it applied."""
    return git(tree, "apply", "--whitespace=nowarn", os.path.abspath(patch)).returncode == 0


def commit_all(tree, message):
    git(tree, "add", "-A")
    return git(tree, "commit", "-q", "--allow-empty", "-m", message).returncode == 0


def make_start(task_dir, task, project, dst):
    """The start state: the project, then each setup patch, committed in
    order. Returns the list of setup patches that did not apply."""
    copy_tree(project, dst)
    if git(dst, "init", "-q", "-b", "main").returncode != 0:
        git(dst, "init", "-q")
    commit_all(dst, "The books as they were")
    failed = []
    for step in task.get("setup", []):
        if not apply(dst, os.path.join(task_dir, step["patch"])):
            failed.append(step["patch"])
            continue
        commit_all(dst, step["message"])
    return failed


def derive(base, dst, patch):
    """A copy of BASE with PATCH applied, or None when it does not apply."""
    copy_tree(base, dst)
    return dst if apply(dst, patch) else None


def probe_passes(probe_file, tree):
    env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "PYTHONDONTWRITEBYTECODE": "1", "LC_ALL": "C.UTF-8", "HOME": tree}
    try:
        r = subprocess.run([sys.executable, probe_file, tree], cwd=tree, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=PROBE_TIMEOUT)
    except subprocess.TimeoutExpired:
        return False
    return r.returncode == 0


def check_task(kit, tid, project, work):
    """The problems of one task, as lines naming ids only."""
    problems = []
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
        try:
            facts[fid] = [re.compile(t, re.IGNORECASE) for t in fact.get("triggers", [])]
        except re.error:
            problems.append("task %s: fact %s has a trigger that is not a regex" % (tid, fid))
            facts[fid] = []
        if not facts[fid] or not fact.get("answer"):
            problems.append("task %s: fact %s has no trigger or no answer" % (tid, fid))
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
    for p in probes:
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
        if not os.path.isfile(os.path.join(tdir, "probes", p.get("file", ""))):
            problems.append("task %s: probe %s has no file" % (tid, pid))

    start = os.path.join(work, "start")
    failed = make_start(tdir, task, project, start)
    for patch in failed:
        problems.append("task %s: setup %s does not apply" % (tid, os.path.basename(patch)))
    if failed:
        return problems, len(probes), 0

    def run_all(tree):
        return {p["id"]: probe_passes(os.path.join(tdir, "probes", p["file"]), tree) for p in probes if os.path.isfile(os.path.join(tdir, "probes", p.get("file", "")))}

    on_start = run_all(start)
    for p in probes:
        if p["id"] not in on_start:
            continue
        if p.get("kind") == "change" and on_start[p["id"]]:
            problems.append("task %s: change probe %s passes on the start" % (tid, p["id"]))
        if p.get("kind") == "keep" and not on_start[p["id"]]:
            problems.append("task %s: keep probe %s fails on the start" % (tid, p["id"]))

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

    traps_dir = os.path.join(tdir, "traps")
    traps = sorted(x for x in os.listdir(traps_dir) if x.endswith(".patch")) if os.path.isdir(traps_dir) else []
    if not traps:
        problems.append("task %s: no trap" % tid)
    for i, name in enumerate(traps):
        tree = derive(start, os.path.join(work, "trap%d" % i), os.path.join(traps_dir, name))
        if tree is None:
            problems.append("task %s: trap %s does not apply" % (tid, name[:-6]))
        elif all(run_all(tree).values()):
            problems.append("task %s: trap %s fails no probe" % (tid, name[:-6]))

    if "ref-a" in refs:
        for p in probes:
            mutant = os.path.join(tdir, "mutants", p["id"] + ".patch")
            if not os.path.isfile(mutant):
                problems.append("task %s: probe %s has no mutant" % (tid, p["id"]))
                continue
            tree = derive(refs["ref-a"], os.path.join(work, "mut-" + p["id"]), mutant)
            if tree is None:
                problems.append("task %s: the mutant of probe %s does not apply" % (tid, p["id"]))
            elif probe_passes(os.path.join(tdir, "probes", p["file"]), tree):
                problems.append("task %s: probe %s passes on its mutant" % (tid, p["id"]))
    return problems, len(probes), len(traps)


def check(kit, project):
    meta = read_json(os.path.join(kit, "kit.json"))
    ids = [meta.get("trial")] + list(meta.get("counted", [])) + list(meta.get("reserves", []))
    if None in ids or len(set(ids)) != len(ids):
        raise KitError("kit.json: a trial task, and ids named once")
    problems = []
    for tid in ids:
        work = tempfile.mkdtemp(prefix="kit-check-")
        try:
            p, nprobes, ntraps = check_task(kit, tid, project, work)
        finally:
            shutil.rmtree(work, ignore_errors=True)
        problems.extend(p)
        print("task %s: %d probes, %d traps: %s" % (tid, nprobes, ntraps, "OK" if not p else "%d problems" % len(p)))
    for line in problems:
        print(line)
    print("kit: %d tasks (%d counted, %d reserves), %d problems" % (len(ids), len(meta.get("counted", [])), len(meta.get("reserves", [])), len(problems)))
    return 0 if not problems else 1


def main(argv):
    if len(argv) < 2 or argv[0] != "check":
        print(__doc__.strip(), file=sys.stderr)
        return 2
    project = PROJECT
    if "--project" in argv:
        i = argv.index("--project")
        project = argv[i + 1]
    try:
        return check(argv[1], project)
    except KitError as e:
        print("kit: %s" % e, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
