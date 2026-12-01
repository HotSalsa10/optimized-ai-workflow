#!/usr/bin/env bash
# Plants for tests/bench-grade.test.sh (step 10.4): each break in the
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
                out[p["id"]] = r.returncode == 0
---
                out[p["id"]] = True
=== METHOD-ACTIVE not masked | tests/bench/tools/grade.py | masking leaves no trace of the method
    r"METHOD-ACTIVE",
---
    r"METHOD-ACTIVE-OFF",
=== the record paths not masked | tests/bench/tools/grade.py | masking leaves no trace of the method
    r"docs/tasks/",
---
    r"docs/tasks-off/",
=== the leak check that always passes | tests/bench/tools/grade.py | the leak check refuses a packet that still names the method
        if found:
            print("leaks: %d trace words" % len(found))
---
        if False:
            print("leaks: %d trace words" % len(found))
=== the order of edit and test ignored | tests/bench/tools/grade.py | an edit after the last test reads not tested
    return last_test > last_edit and last_test > 0
---
    return last_test > 0
=== a write by sed not counted as an edit | tests/bench/tools/grade.py | a sed write in place after the last test reads not tested
WRITE_IN_BASH = re.compile(r"(?:\bsed\s+-i|
---
WRITE_IN_BASH = re.compile(r"(?:\bsed\s+-x|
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
PLANTS-END
plant_data "$work/plants.txt" tests/bench-grade.test.sh only
drop_sandbox "$work" || true
echo "plants: bench grader: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
[ "$tests_fail" -eq 0 ]
