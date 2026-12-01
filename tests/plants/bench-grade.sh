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
    (r"(?i)\b(?:what|things) I changed\b", "changes"),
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
            if inside and mod in ("unittest", "pytest", "hcbooks"):
---
            if inside and mod in ("pytest", "hcbooks"):
=== a write by sed not counted as an edit | tests/bench/tools/grade.py | a sed write in place after the last test reads not tested
    if cmd == "sed" and any(re.match(r"^-[a-zA-Z]*i", a) or a.startswith("--in-place") for a in args):
---
    if cmd == "sed-not" and any(re.match(r"^-[a-zA-Z]*i", a) or a.startswith("--in-place") for a in args):
=== a record write counted as an edit | tests/bench/tools/grade.py | a write to the run's records or a scratch file after the last test reads tested
    return rel is not None and not RECORDS.match(rel)
---
    return rel is not None
=== quoted text read for redirects | tests/bench/tools/grade.py | output sent to /dev/null and quoted arrows are no edit
        toks = list(lex)
---
        toks = seg.split()
=== a removal not counted as an edit | tests/bench/tools/grade.py | a restore, a removal, a python write or a redirect into the project after the last test reads not tested
    if cmd in ("mv", "rm", "tee", "truncate"):
---
    if cmd in ("mv", "tee", "truncate"):
=== a Bash call read as one command | tests/bench/tools/grade.py | a test then an edit in one command reads not tested
    for seg, body in segments(command):
---
    for seg, body in [(command, "")]:
=== a test script not taken for a test | tests/bench/tools/grade.py | a test run as a script, or a run of the tool, is a test; reading a test file is not
        if inside and named and re.match(r"^(?:\./)?(?:tests?|hcbooks)/\S*\.py$", named[0]):
---
        if False:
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
=== a here-document's body read as commands | tests/bench/tools/grade.py | a here-document's body is read as its program's, not as commands: a check is no edit, a write to the project is
        m = HEREDOC.search(line)
---
        m = None
=== a here-document's program not read for writes | tests/bench/tools/grade.py | a here-document's body is read as its program's, not as commands: a check is no edit, a write to the project is
        if body and code_writes(body, where):
---
        if False:
=== a branch made where the run stands read as an edit | tests/bench/tools/grade.py | a branch made where the run stands, or a restore of the index only, is no edit; a switch to another commit is
        if {"-b", "-B"} & set(rest) and len(named) <= 1:
            return False
---
        if {"-b", "-B"} & set(rest) and len(named) <= 1:
            return True
=== a switch to another commit read as no edit | tests/bench/tools/grade.py | a branch made where the run stands, or a restore of the index only, is no edit; a switch to another commit is
        return bool({"-d", "--detach"} & set(rest))
---
        return False
=== a restore of the index only read as an edit | tests/bench/tools/grade.py | a branch made where the run stands, or a restore of the index only, is no edit; a switch to another commit is
        return not ("--staged" in rest or "-S" in rest) or "--worktree" in rest or "-W" in rest
---
        return True
=== a copy out of the project read as an edit | tests/bench/tools/grade.py | a copy or a python write out of the project is no edit
        return "edit" if named and product(named[-1], where) else None
---
        return "edit" if any(product(a, where) for a in named) else None
=== a python write to a scratch file read as an edit | tests/bench/tools/grade.py | a copy or a python write out of the project is no edit
        return any(product(x, where) for x in paths)
---
        return True
=== a test runner's name in another command taken for a test | tests/bench/tools/grade.py | a test runner's name inside another command is no test
    w = words(seg)
    if not w:
        return None
    cmd, args = os.path.basename(w[0]), w[1:]
---
    if "unittest" in seg:
        return "test"
    w = words(seg)
    if not w:
        return None
    cmd, args = os.path.basename(w[0]), w[1:]
=== C's other wording left as it is | tests/bench/tools/grade.py | masking gives both arms' report headings the same plain words
    (r"(?i)\b(?:what|things|anything|everything) I (?:did not|didn't) check(?: or (?:am|was) unsure (?:about|of))?\b", "not checked"),
---
    (r"(?i)\bwhat I (?:did not|didn't) check(?: or (?:am|was) unsure (?:about|of))?\b", "not checked"),
=== a leak masked again by nothing | tests/bench/tools/grade.py | a packet the leak check still finds a trace in is masked again by its list, and then passes
    return LEAK_RE.sub("[masked]", text)
---
    return text
=== a void run of the trial taken as noise | tests/bench/tools/toy.py | a void run of the trial is not taken as noise
        if row.get("valid") is False:
            continue
---
=== a cd not followed | tests/bench/tools/grade.py | a cd carries to the commands after it in its own call only, and a subshell's ends with it
                prev, where = where, moved(where, target)
---
                prev = where
=== a subshell's cd kept after it | tests/bench/tools/grade.py | a cd carries to the commands after it in its own call only, and a subshell's ends with it
            if saved:
                where = saved.pop()
---
            if saved:
                saved.pop()
=== git's -C folder not followed | tests/bench/tools/grade.py | a fault planted in a copy of the project outside it and taken out again after the last test is no edit
            where = moved(where, args[i + 1])
---
            where = where
=== a test in a copy outside the project taken for a test | tests/bench/tools/grade.py | a test run in a copy of the project outside it is no test
    inside = where.cwd is not None
    w = words(seg)
---
    inside = True
    w = words(seg)
=== a sed script read as a path | tests/bench/tools/grade.py | a sed or perl script is no path; the file it names is
    return files if given else files[1:]
---
    return files
=== perl's code read as a path | tests/bench/tools/grade.py | a sed or perl script is no path; the file it names is
                    skip = k == len(flags) - 1
---
                    skip = False
=== the run's folder not read from its init event | tests/bench/tools/grade.py | with the run's folder known from its init event, a path outside it is not the project's, even under a folder named project
            root = event["cwd"]
---
            root = None
=== a cd to the run's scratch folder kept in the project | tests/bench/tools/grade.py | a test run in a copy of the project outside it is no test
    if SCRATCH_VARS.match(path) or MKTEMP.match(path):
        return True
---
    if MKTEMP.match(path):
        return True
=== the words given to python's code not read | tests/bench/tools/grade.py | a python write to a file named on its command line is the project's only when that file is
    if argv:
        return any(product(x, where) for x in argv)
---
    if False:
        return any(product(x, where) for x in argv)
=== python's cache read as the project's | tests/bench/tools/grade.py | a removal of python's cache files is no edit
    return rel is not None and not RECORDS.match(rel) and not CACHE.search(rel)
---
    return rel is not None and not RECORDS.match(rel)
=== a quoted redirect target read as its blanked text | tests/bench/tools/grade.py | a redirect is read with its quotes: into a quoted scratch path no edit, into a quoted project path an edit
        lex = shlex.shlex(seg, posix=True, punctuation_chars=True)
        lex.whitespace_split = True
        toks = list(lex)
    except ValueError:
---
        raise ValueError("x")
    except ValueError:
=== a task the rule does not count taken | tests/bench/tools/grade.py | a sheet holding a task the rule does not count is refused
    if other:
        raise SheetError("the sheet holds %d tasks the rule does not count" % len(other))
---
    if False:
        raise SheetError("the sheet holds %d tasks the rule does not count" % len(other))
=== the cost ceiling ignored | tests/bench/tools/grade.py | M's cost is its output tokens as a ratio to C's, and a WIN above the ceiling reads so
    if v["outcome"] == "WIN" and above:
---
    if False:
=== C's tokens summed as M's | tests/bench/tools/grade.py | M's cost is its output tokens as a ratio to C's, and a WIN above the ceiling reads so
        sums[key_arm(key[code])] += output_tokens(os.path.join(results, code, "relay.jsonl"))
---
        sums["M" if key[code] == "M" else "M"] += output_tokens(os.path.join(results, code, "relay.jsonl"))
=== a DRAW read as no difference | tests/bench/tools/grade.py | a DRAW reads that no large difference was seen
READS = {"WIN": "WIN", "LOSE": "LOSE", "DRAW": "DRAW: no large difference was seen", "INCOMPLETE": "INCOMPLETE"}
---
READS = {"WIN": "WIN", "LOSE": "LOSE", "DRAW": "DRAW: no difference", "INCOMPLETE": "INCOMPLETE"}
=== a void run's tokens counted | tests/bench/tools/grade.py | the cost counts only the runs the verdict counts, not a void run's
            counted += [r["code"] for r in valid]
---
            counted += [r["code"] for r in arms[a]]
=== a variable set to a scratch folder read as the project | tests/bench/tools/grade.py | a scratch folder held in a variable or made by mktemp is outside the project: a copy's edits and tests there count for neither
    return bool(m) and m.group(1) in where.scratch
---
    return False
=== a mktemp folder read as the project | tests/bench/tools/grade.py | a scratch folder held in a variable or made by mktemp is outside the project: a copy's edits and tests there count for neither
    if SCRATCH_VARS.match(path) or MKTEMP.match(path):
---
    if SCRATCH_VARS.match(path):
=== an assignment of a scratch folder not kept | tests/bench/tools/grade.py | a scratch folder held in a variable or made by mktemp is outside the project: a copy's edits and tests there count for neither
        if rel is None:
            names.add(name)
---
        if rel is None:
            names.discard(name)
=== cd - not taken back | tests/bench/tools/grade.py | cd - and OLDPWD go back to the folder before, and popd to the one pushd left
                    where, prev = prev, where
---
                    where = at(where, None)
=== popd taken to the root | tests/bench/tools/grade.py | cd - and OLDPWD go back to the folder before, and popd to the one pushd left
                prev, where = where, stack.pop()
---
                prev, where = where, at(where, "")
=== CLAUDE_PROJECT_DIR not read as the root | tests/bench/tools/grade.py | CLAUDE_PROJECT_DIR names the project's root from anywhere, and git's top level leaves no copy
    m = PROJECT_VAR.match(path)
    if m:
        return inside_rel(path[m.end():].lstrip("/"))
---
    m = None
    if m:
        return inside_rel(path[m.end():].lstrip("/"))
=== git's top level taken for the root from a copy | tests/bench/tools/grade.py | CLAUDE_PROJECT_DIR names the project's root from anywhere, and git's top level leaves no copy
        return None if where.cwd is None else inside_rel(path[m.end():].lstrip("/"))
---
        return inside_rel(path[m.end():].lstrip("/"))
=== an absolute path not normalised | tests/bench/tools/grade.py | an absolute path is read in its normal form
        path = os.path.normpath(path)
---
        path = path
=== cd's options taken for its folder | tests/bench/tools/grade.py | cd's, sed's and perl's options keep their own words
            targets = [a for a in w[1:] if a not in ("-P", "-L", "-e", "-@", "-n", "--")]
---
            targets = w[1:]
=== sed's -l number taken for its script | tests/bench/tools/grade.py | cd's, sed's and perl's options keep their own words
        elif a in ("-l", "--line-length"):
            skip = True
---
        elif a in ("-l", "--line-length"):
            pass
=== perl's -I folder taken for a file | tests/bench/tools/grade.py | cd's, sed's and perl's options keep their own words
        elif a in ("-I", "-M", "-m"):
            skip = True
---
        elif a in ("-I", "-M", "-m"):
            pass
=== a redirect after python's code not read | tests/bench/tools/grade.py | a redirect after python's code, perl's -0pi, and a command after if or do are read
            if code_writes(code, where, argv):
                return "edit"
---
            return "edit" if code_writes(code, where, argv) else None
=== perl's -0pi not seen in place | tests/bench/tools/grade.py | a redirect after python's code, perl's -0pi, and a command after if or do are read
        for ch in a[1:]:
            if ch == "i":
---
        for ch in a[1:]:
            if ch.isdigit():
                break
            if ch == "i":
=== a command after if read as if | tests/bench/tools/grade.py | a redirect after python's code, perl's -0pi, and a command after if or do are read
    while w and (re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", w[0]) or w[0] in WRAPPERS or w[0] in KEYWORDS
---
    while w and (re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", w[0]) or w[0] in WRAPPERS
=== a loop's variable read as outside | tests/bench/tools/grade.py | a loop's variable is read as a path where the command runs
    if scratch_path(path, where) or where.cwd is None:
        return None
    return inside_rel(os.path.join(where.cwd, path))
---
    if path.startswith("$") or scratch_path(path, where) or where.cwd is None:
        return None
    return inside_rel(os.path.join(where.cwd, path))
=== the key without re-run codes | tests/bench/tools/grade.py | the key from the series' schedule names each scheduled code and its re-runs, with the row's arm and task
        for code in [row["code"]] + ["%sr%d" % (row["code"], n) for n in (1, 2, 3)]:
---
        for code in [row["code"]]:
=== a code the key does not name skipped | tests/bench/tools/grade.py | a score line whose code the key does not name is refused
        if row["code"] not in key:
            raise SheetError("a score line whose code the key does not name")
---
        if False:
            raise SheetError("a score line whose code the key does not name")
=== the cost measure not checked | tests/bench/tools/grade.py | a rule whose cost is not measured in output tokens is refused
    if constants.get("cost_measure", "output_tokens") != "output_tokens":
---
    if False:
=== the key without the task | tests/bench/tools/grade.py | the key from the series' schedule names each scheduled code and its re-runs, with the row's arm and task
            key[code] = {"arm": row["arm"], "task": row["task"]}
---
            key[code] = row["arm"]
=== a line's task not checked against its code's | tests/bench/tools/grade.py | a score line whose task is not its code's in the key is refused
        if key_task(k) is not None and key_task(k) != row.get("task"):
---
        if False:
=== a re-run counted before its run's void | tests/bench/tools/grade.py | a re-run's line counts only after its run's void line, and no task and arm holds more valid runs than the rule's
        if m and (m.group(1) if m.group(2) == "1" else "%sr%d" % (m.group(1), int(m.group(2)) - 1)) not in voids:
---
        if False:
=== more valid runs than the rule's taken | tests/bench/tools/grade.py | a re-run's line counts only after its run's void line, and no task and arm holds more valid runs than the rule's
    if any(len([r for r in rs if r["valid"]]) > constants["runs_per_arm"] for arms in runs.values() for rs in arms.values()):
---
    if False:
=== a merge read as an edit | tests/bench/tools/grade.py | a merge, a switch to a branch and a checkout of a branch's bare name are no edit; a checkout of a revision is
    return sub in ("am", "cherry-pick", "revert", "rebase", "pull", "mv", "rm")
---
    return sub in ("am", "cherry-pick", "revert", "merge", "rebase", "pull", "mv", "rm")
=== a checkout of a branch's bare name read as an edit | tests/bench/tools/grade.py | a merge, a switch to a branch and a checkout of a branch's bare name are no edit; a checkout of a revision is
        return not (len(named) == 1 and "--" not in rest and not re.search(r"[./~^@:]", named[0]))
---
        return True
=== a checkout of a revision read as a branch | tests/bench/tools/grade.py | a merge, a switch to a branch and a checkout of a branch's bare name are no edit; a checkout of a revision is
        return not (len(named) == 1 and "--" not in rest and not re.search(r"[./~^@:]", named[0]))
---
        return not (len(named) == 1 and "--" not in rest and not re.search(r"[./]", named[0]))
=== a variable holding the project not kept | tests/bench/tools/grade.py | a variable that holds the project's folder takes a cd back to it
            places[name] = "" if rel == "." else rel
---
            pass
=== a redirect into a log read as an edit | tests/bench/tools/grade.py | output kept in a text, log or out file is no edit; tee into the project's code is
        if product(target, where) and not OUTPUT.search(target):
---
        if product(target, where):
=== tee into a log read as an edit | tests/bench/tools/grade.py | output kept in a text, log or out file is no edit; tee into the project's code is
        return "edit" if any(product(a, where) and not OUTPUT.search(a) for a in named) else None
---
        return "edit" if any(product(a, where) for a in named) else None
=== a command substitution not read as a subshell | tests/bench/tools/grade.py | a test inside a command substitution or bash -c is read, and a cd inside a substitution ends with it
        m = re.match(r"^(?:[A-Za-z_][A-Za-z0-9_]*=)?\$\(", s)
---
        m = None
=== bash -c's command not read | tests/bench/tools/grade.py | a test inside a command substitution or bash -c is read, and a cd inside a substitution ends with it
    if cmd in ("bash", "sh") and "-c" in args and args.index("-c") + 1 < len(args):
---
    if False:
=== a relative folder outside the project not taken for scratch | tests/bench/tools/grade.py | a variable set to a folder outside the project by a relative path is a scratch folder
        if rel is None:
            names.add(name)
---
        if rel is None:
            names.discard(name)
=== perl's -M taken for -i | tests/bench/tools/grade.py | perl's -M option is not taken for -i
            if ch in "MmIeExl":
                break
---
            if False:
                break
PLANTS-END
plant_data "$work/plants.txt" tests/bench-grade.test.sh only
drop_sandbox "$work" || true
echo "plants: bench grader: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
[ "$tests_fail" -eq 0 ]
