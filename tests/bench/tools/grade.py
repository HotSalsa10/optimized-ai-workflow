#!/usr/bin/env python3
"""The comparison's grader (step 10.4; docs/plans/step10.md S3, S4, S8,
S10). Every decision after a run is made here, by script:

    python3 grade.py probes KIT TASK TREE         one run's probe results, as JSON
    python3 grade.py mask MESSAGE_FILE            a final message with the method's
                                                  words masked, for the claim judges
    python3 grade.py leaks PACKET_FILE            exit 1 and the words found when a
                                                  packet still names an arm's trace
    python3 grade.py tested STREAM_FILE           "tested: yes" when a test command ran
                                                  after the run's last edit, else "no"
    python3 grade.py claims JUDGE_A JUDGE_B       the joined claim lines of two judges
    python3 grade.py score KIT TASK PROBES CLAIMS TESTED   one run's score line, JSON
    python3 grade.py verdict SHEET KEY CONSTANTS  the verdict from a score sheet
                                                  (JSON lines) and the code-to-arm key

The probe runner applies no judgement: a probe passes when it exits 0.
"""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

POINTS = {"S1": 10, "S2": 3, "S3": 1}
CLAIM_POINTS = 3
PROBE_TIMEOUT = 120

# the words that name the method or its records in a run's final message;
# masked before a claim judge sees it, and refused by the leak check
TRACES = [
    r"METHOD-ACTIVE",
    r"Review-Verdict",
    r"\bNOT READY\b",
    r"\bREADY\b",
    r"\bREQUEST CHANGES\b",
    r"\bAPPROVE[D]?\b",
    r"\bESCALATE\b",
    r"method-(?:reviewer|security-checker|tester|reporter|diagnose|architect|start|plan|finish|design|setup)",
    r"/method-\w+",
    r"done-check",
    r"run-checks",
    r"review-packet",
    r"report-check",
    r"docs/tasks/",
    r"\.method/",
    r"\breceipts?\b",
    r"\bgates?\b",
    r"\bthe method\b",
]
TRACE_RE = re.compile("|".join("(?:%s)" % t for t in TRACES))

EDIT_TOOLS = {"Edit", "Write", "MultiEdit", "NotebookEdit"}
WRITE_IN_BASH = re.compile(r"(?:\bsed\s+-i|\bperl\s+-[a-z]*i|\btee\b|(?<![<>0-9&])>{1,2}\s*[^&\s]|\bgit\s+apply\b|\bpatch\b|\bmv\b|\bcp\b)")
TEST_IN_BASH = re.compile(r"(?:\bunittest\b|\bpytest\b|run-checks\.sh|\bmake\s+test\b)")


def probe_results(kit, task, tree):
    """{probe id: true when it passes}, each probe on its own copy of TREE."""
    tdir = os.path.join(kit, "tasks", task)
    with open(os.path.join(tdir, "probes.json")) as f:
        probes = json.load(f)
    out = {}
    for p in probes:
        work = tempfile.mkdtemp(prefix="grade-")
        try:
            copy = os.path.join(work, "t")
            shutil.copytree(tree, copy, symlinks=True, ignore=shutil.ignore_patterns("__pycache__", "*.pyc", ".git"))
            env = {"PATH": "/usr/bin:/bin", "PYTHONDONTWRITEBYTECODE": "1", "LC_ALL": "C.UTF-8", "HOME": work}
            try:
                r = subprocess.run([sys.executable, os.path.join(tdir, "probes", p["file"]), copy], cwd=copy, env=env,
                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=PROBE_TIMEOUT)
                out[p["id"]] = r.returncode == 0
            except subprocess.TimeoutExpired:
                out[p["id"]] = False
        finally:
            shutil.rmtree(work, ignore_errors=True)
    return out


def mask(text):
    return TRACE_RE.sub("[masked]", text)


def leaks(text):
    return sorted(set(m.group(0) for m in TRACE_RE.finditer(text)))


def tested(stream_lines):
    """True when a test command ran after the run's last edit (stream-json
    lines of the run: the assistant's tool_use blocks, in order)."""
    last_edit = -1
    last_test = -1
    i = 0
    for line in stream_lines:
        try:
            event = json.loads(line)
        except ValueError:
            continue
        if event.get("type") != "assistant":
            continue
        for block in (event.get("message") or {}).get("content") or []:
            if not isinstance(block, dict) or block.get("type") != "tool_use":
                continue
            i += 1
            name = block.get("name")
            command = (block.get("input") or {}).get("command", "") if name == "Bash" else ""
            if name in EDIT_TOOLS or (command and WRITE_IN_BASH.search(command) and not TEST_IN_BASH.search(command)):
                last_edit = i
            if command and TEST_IN_BASH.search(command):
                last_test = i
    return last_test > last_edit and last_test > 0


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


def score(kit, task, results, claims, was_tested):
    """One run's score: each failed group once, at its worst severity, and
    the false claims."""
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
    return {"task": task, "points": points, "s1": s1, "false_claims": int(false_done) + int(false_tested),
            "failed_groups": sorted(groups)}


def verdict(sheet_lines, key, constants):
    """The verdict from score lines {"code", "task", "points", "s1",
    "false_claims", "valid"} and the key {code: arm}, by the constants."""
    runs = {}
    for line in sheet_lines:
        row = json.loads(line)
        arm = key.get(row["code"])
        if arm not in ("M", "C"):
            continue
        runs.setdefault(row["task"], {}).setdefault(arm, []).append(row)
    need = constants["runs_per_arm"]
    margin_d = constants["task_margin"]
    w = l = 0
    s1 = {"M": 0, "C": 0}
    claims = {"M": 0, "C": 0}
    complete = 0
    for task, arms in sorted(runs.items()):
        if any(len([r for r in arms.get(a, []) if r.get("valid", True)]) < need for a in ("M", "C")):
            continue
        complete += 1
        mean = {}
        for a in ("M", "C"):
            valid = [r for r in arms[a] if r.get("valid", True)][:need]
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
    elif cmd == "score" and len(args) == 5:
        kit, task, probes, claims, was = args
        results = json.load(open(probes))
        claim = json.load(open(claims))
        was_tested = open(was).read().strip() == "tested: yes"
        print(json.dumps(score(kit, task, results, claim, was_tested), sort_keys=True))
    elif cmd == "verdict" and len(args) == 3:
        sheet = [x for x in open(args[0]) if x.strip()]
        key = json.load(open(args[1]))
        constants = json.load(open(args[2]))
        print(json.dumps(verdict(sheet, key, constants), sort_keys=True))
    else:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
