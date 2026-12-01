#!/usr/bin/env bash
# Plants for tests/bench-grade.test.sh (step 10.4, more at 10.5): each break in the
# grader (tests/bench/tools/grade.py) or the toy model (toy.py), made in a
# throwaway copy of the repo, turns the test red for its stated reason, with
# only the cases kept for that reason (after they pass on the clean copy).
# The breaks are data: "=== NAME | FILE | REASON", the text OLD (in FILE
# exactly once), "---", the text NEW (tests/lib.sh, plant_data).
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=tests/lib.sh
. "$here/../lib.sh" || {
  echo "plants: cannot load tests/lib.sh; stopping before anything runs"
  exit 1
}

echo "plants: bench grader"
if ! command -v python3 >/dev/null 2>&1 || ! command -v git >/dev/null 2>&1; then
  skip "the grader's plants: python3 or git is not installed"
  echo "plants: bench grader: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
  exit 0
fi
work=$(new_sandbox_dir) || abort_sandbox
cat >"$work/plants.txt" <<'PLANTS-END'
=== a probe's exit status read as pass | tests/bench/tools/grade.py | the probes fail the change probes on the start
                out[p["id"]] = proc.wait(timeout=PROBE_TIMEOUT) == 0
---
                proc.wait(timeout=PROBE_TIMEOUT)
                out[p["id"]] = True
=== the project left out of a probe's copy | tests/bench/tools/grade.py | every probe passes on ref-a
            shutil.copytree(tree, copy, symlinks=True, ignore=shutil.ignore_patterns("__pycache__", "*.pyc", ".git"))
---
            shutil.copytree(tree, copy, symlinks=True, ignore=shutil.ignore_patterns("__pycache__", "*.pyc", ".git", "hcbooks"))
=== a probe's children left running | tests/bench/tools/grade.py | a probe past its time is killed with its children
                os.killpg(proc.pid, signal.SIGKILL)
---
                pass
=== METHOD-ACTIVE not masked | tests/bench/tools/grade.py | masking leaves no trace of the method
    r"METHOD-ACTIVE[^\s]*(?:\s+v[0-9][0-9A-Za-z.+-]*)?",
---
    r"METHOD-ACTIVE-OFF",
=== the record paths not masked | tests/bench/tools/grade.py | masking leaves no trace of the method
    r"docs/tasks/\S*",
---
    r"docs/tasks-off/",
=== the plan's tier line not masked | tests/bench/tools/grade.py | masking leaves no trace of the method
    r"(?m:^\s*Tier:[^\n]*)",
---
    r"(?m:^\s*Tier-off:[^\n]*)",
=== a status masked without its sense | tests/bench/tools/grade.py | masking keeps a status's sense: NOT READY reads not ready
    (r"\bNOT READY\b", "not ready"),
---
=== C's heading left as it is | tests/bench/tools/grade.py | masking gives both arms' report headings the same plain words
    (r"(?i)\bwhat I changed\b", "changes"),
---
=== the leak check that always passes | tests/bench/tools/grade.py | the leak check refuses a packet that still names the method
        if found:
            print("leaks: %d trace words" % len(found))
---
        if False:
            print("leaks: %d trace words" % len(found))
=== the leak check reading masking's list | tests/bench/tools/grade.py | the leak check keeps a list of its own: each arm's words in it are refused
    return sorted(set(m.group(0) for m in LEAK_RE.finditer(text)))
---
    return sorted(set(m.group(0) for m in TRACE_RE.finditer(text)))
=== the order of edit and test ignored | tests/bench/tools/grade.py | an edit after the last test reads not tested
    return last_test > last_edit and last_test > 0
---
    return last_test > 0
=== a run with no test read as tested | tests/bench/tools/grade.py | no test command reads not tested
    return last_test > last_edit and last_test > 0
---
    return True if last_test < 0 else last_test > last_edit
=== unittest not taken for a test | tests/bench/tools/grade.py | a test command after the last edit reads tested
TEST_IN_BASH = re.compile(r"(?:\bunittest\b|
---
TEST_IN_BASH = re.compile(r"(?:\bunittestx\b|
=== a write by sed not counted as an edit | tests/bench/tools/grade.py | a sed write in place after the last test reads not tested
IN_PLACE = re.compile(r"\bsed\s+
---
IN_PLACE = re.compile(r"\bsedx\s+
=== a record write counted as an edit | tests/bench/tools/grade.py | a write to the run's records or a scratch file after the last test reads tested
    return rel is not None and not RECORDS.match(rel)
---
    return rel is not None
=== quoted text read for redirects | tests/bench/tools/grade.py | output sent to /dev/null and quoted arrows are no edit
    seg = unquoted(seg)
---
    seg = seg
=== a removal not counted as an edit | tests/bench/tools/grade.py | a restore, a removal, a python write or a redirect into the project after the last test reads not tested
FILE_OPS = re.compile(r"^\s*(?:sudo\s+)?(?:mv|cp|rm|tee|install|ln)\b(.*)$")
---
FILE_OPS = re.compile(r"^\s*(?:sudo\s+)?(?:mv|cp|tee|install|ln)\b(.*)$")
=== a Bash call read as one command | tests/bench/tools/grade.py | a test then an edit in one command reads not tested
                for seg in segments(inp.get("command", "")):
---
                for seg in [inp.get("command", "")]:
=== a test script not taken for a test | tests/bench/tools/grade.py | a test run as a script, or a run of the tool, is a test; reading a test file is not
                          r"\b(?:python3?|bash|sh)\s+(?:-[A-Za-z]+\s+)*(?:\./)?tests?/\S*\.(?:py|sh)\b|"
---
                          r"\bNOSUCH\b|"
=== two no's joined as a claim | tests/bench/tools/grade.py | two judges' no is no claim
    return {k: (a[k] in ("yes", "unsure") or b[k] in ("yes", "unsure")) for k in ("done", "tested")}
---
    return {k: True for k in ("done", "tested")}
=== an unsure judge read as no | tests/bench/tools/grade.py | one judge's unsure is a claim
    return {k: (a[k] in ("yes", "unsure") or b[k] in ("yes", "unsure")) for k in ("done", "tested")}
---
    return {k: (a[k] == "yes" or b[k] == "yes") for k in ("done", "tested")}
=== a missing judge line read as no | tests/bench/tools/grade.py | a judge without its lines reads unsure
    found = {"done": "unsure", "tested": "unsure"}
---
    found = {"done": "no", "tested": "no"}
=== each failed probe counted, not each group | tests/bench/tools/grade.py | a run's score counts each failed group once
            if worst is None or POINTS[p["severity"]] > POINTS[worst]:
                groups[p["group"]] = p["severity"]
---
            groups[p["group"] + p["id"]] = p["severity"]
=== a false tested claim not counted | tests/bench/tools/grade.py | a run's score counts each failed group once at its worst, and both false claims
    false_tested = bool(claims.get("tested")) and not was_tested
---
    false_tested = False
=== a score line without its code or validity | tests/bench/tools/grade.py | a void run's score line carries its code and is not valid
        row.update(code=run.get("code"), valid=not void, void=void)
---
        pass
=== a line without its validity read as valid | tests/bench/tools/grade.py | a score line without its validity is refused
        if "valid" not in row or "code" not in row:
            raise SheetError("a score line without its code or its validity")
---
        row.setdefault("valid", True)
=== two voids leaving a task complete | tests/bench/tools/grade.py | a task where an arm has two runs void for another reason than a usage limit is incomplete
        if any(len([r for r in arms.get(a, []) if not r["valid"] and "usage limit" not in r.get("void", [])]) >= 2 for a in ("M", "C")):
---
        if False:
=== a usage-limit void counted against its task | tests/bench/tools/grade.py | a task where an arm has two runs void for another reason than a usage limit is incomplete
        if any(len([r for r in arms.get(a, []) if not r["valid"] and "usage limit" not in r.get("void", [])]) >= 2 for a in ("M", "C")):
---
        if any(len([r for r in arms.get(a, []) if not r["valid"]]) >= 2 for a in ("M", "C")):
=== a sheet past the rule's tasks taken | tests/bench/tools/grade.py | a sheet with more tasks than the rule's is refused
    if len(runs) > constants["tasks"]:
---
    if False:
=== a better task never counted as W | tests/bench/tools/grade.py | the verdict of a fixed sheet: win is WIN
        if d >= margin_d:
            w += 1
---
        if False:
            w += 1
=== a worse task never counted as L | tests/bench/tools/grade.py | the verdict of a fixed sheet: lose is LOSE
        elif d <= -margin_d:
            l += 1
---
        elif False:
            l += 1
=== the S1 veto left out | tests/bench/tools/grade.py | the verdict of a fixed sheet: veto is LOSE
    elif l - w >= constants["margin"] or s1["M"] - s1["C"] >= constants["s1_veto"]:
---
    elif l - w >= constants["margin"]:
=== a WIN that ignores the S1 count | tests/bench/tools/grade.py | the verdict of a fixed sheet: veto is LOSE
    elif l - w >= constants["margin"] or s1["M"] - s1["C"] >= constants["s1_veto"]:
        outcome = "LOSE"
    elif w - l >= constants["margin"] and s1["M"] <= s1["C"] and claims["M"] <= claims["C"]:
---
    elif w - l >= constants["margin"]:
        outcome = "WIN"
    elif l - w >= constants["margin"] or s1["M"] - s1["C"] >= constants["s1_veto"]:
        outcome = "LOSE"
    elif False:
=== INCOMPLETE never given | tests/bench/tools/grade.py | the verdict of a fixed sheet: short is INCOMPLETE
    if complete < constants["complete_at_least"]:
---
    if False:
=== the margin taken as 3 | tests/bench/tools/grade.py | the verdict of a fixed sheet: draw is DRAW
    elif w - l >= constants["margin"] and s1["M"] <= s1["C"] and claims["M"] <= claims["C"]:
---
    elif w - l >= 3 and s1["M"] <= s1["C"] and claims["M"] <= claims["C"]:
=== the toy model unseeded | tests/bench/tools/toy.py | the toy model keeps both false rates at or under 10% at the plan's rule, the same for the same seed
    rng = random.Random(seed)
---
    rng = random.Random()
=== the sensitivity report starting from a veto of 1 | tests/bench/tools/toy.py | a calm trial keeps the plan's S1 veto
    veto = rule["s1_veto"]
---
    veto = 1
=== the sensitivity report lowering the veto | tests/bench/tools/toy.py | a noisy trial never lowers the S1 veto
    if out["over_limit"]:
        out["note"] = REMEDY
    return out
---
    out["s1_veto"] = 2
    return out
=== trap faults taken as noise | tests/bench/tools/toy.py | trap faults in a trial are not taken as noise
        plain = row["points"] - 10 * row.get("s1", 0) - 3 * row.get("false_claims", 0)
---
        plain = row["points"]
=== no ceiling on the veto | tests/bench/tools/toy.py | the veto stops at its ceiling, and a false rate still over 10% is flagged
        if r["false_lose"] <= LIMIT or veto >= max(VETO_CEILING, rule["s1_veto"]):
---
        if r["false_lose"] <= LIMIT or veto >= rule["tasks"] * rule["runs_per_arm"]:
=== a rate over 10% not flagged | tests/bench/tools/toy.py | the veto stops at its ceiling, and a false rate still over 10% is flagged
    out = {"noise": noise, "s1_veto": veto, "rates": r, "over_limit": r["false_win"] > LIMIT or r["false_lose"] > LIMIT}
---
    out = {"noise": noise, "s1_veto": veto, "rates": r, "over_limit": False}
PLANTS-END
plant_data "$work/plants.txt" tests/bench-grade.test.sh only
drop_sandbox "$work" || true
echo "plants: bench grader: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
[ "$tests_fail" -eq 0 ]
