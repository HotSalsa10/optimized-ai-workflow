#!/usr/bin/env bash
# Plants for tests/bench-kit.test.sh (step 10.2, more at 10.5): each break in the kit's
# checker, tests/bench/tools/kit.py, made in a throwaway copy of the repo,
# turns the test red for its stated reason, with only the cases kept for
# that reason (after they pass on the clean copy). The breaks are data:
# "=== NAME | FILE | REASON", the text OLD (in FILE exactly once), "---",
# the text NEW (tests/lib.sh, plant_data).
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=tests/lib.sh
. "$here/../lib.sh" || {
  echo "plants: cannot load tests/lib.sh; stopping before anything runs"
  exit 1
}

echo "plants: bench kit checker"
if ! command -v python3 >/dev/null 2>&1 || ! command -v git >/dev/null 2>&1; then
  skip "the kit checker's plants: python3 or git is not installed"
  echo "plants: bench kit checker: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
  exit 0
fi
work=$(new_sandbox_dir) || abort_sandbox
cat >"$work/plants.txt" <<'PLANTS-END'
=== the common line not checked | tests/bench/tools/kit.py | a brief without the common line is named
    if not text or text[-1].strip() != COMMON_LINE:
---
    if not text:
=== a setup patch's failure not reported | tests/bench/tools/kit.py | a setup patch that does not apply is named
        problems.append("task %s: setup %d does not apply" % (tid, i))
---
        pass
=== a setup patch named by its file | tests/bench/tools/kit.py | a setup patch that does not apply is named
        problems.append("task %s: setup %d does not apply" % (tid, i))
---
        problems.append("task %s: setup %s does not apply" % (tid, task["setup"][i - 1]["patch"]))
=== change probes not run on the start | tests/bench/tools/kit.py | a change probe that passes on the start is named
        if p.get("kind") == "change" and on_start[p["id"]]:
---
        if False:
=== keep probes not run on the start | tests/bench/tools/kit.py | a keep probe that fails on the start is named
        if p.get("kind") == "keep" and not on_start[p["id"]]:
---
        if False:
=== ref-b not checked | tests/bench/tools/kit.py | a probe that fails on a reference is named
    for ref in ("ref-a", "ref-b"):
---
    for ref in ("ref-a",):
=== traps not checked | tests/bench/tools/kit.py | a trap that fails no probe is named
        elif all(run_all(tree).values()):
---
        elif False:
=== a trap named by its file | tests/bench/tools/kit.py | a trap that fails no probe is named
            problems.append("task %s: trap %d fails no probe" % (tid, i))
---
            problems.append("task %s: trap %s fails no probe" % (tid, name[:-6]))
=== a missing mutant not reported | tests/bench/tools/kit.py | a probe with no mutant is named
                problems.append("task %s: probe %s has no mutant" % (tid, pid))
                continue
---
                continue
=== mutants not run | tests/bench/tools/kit.py | a mutant its probe passes on is named
            if results[pid]:
---
            if False:
=== a mutant that breaks everything taken | tests/bench/tools/kit.py | a mutant that fails every probe is named
            elif len(runnable) > 1 and not any(ok for other, ok in results.items() if other != pid):
---
            elif False:
=== a brief citation taken on trust | tests/bench/tools/kit.py | a citation of a brief line that does not exist is named
            ok = ref.isdigit() and 1 <= int(ref) <= len(brief) and brief[int(ref) - 1].strip() != ""
---
            ok = ref.isdigit()
=== a fact citation taken on trust | tests/bench/tools/kit.py | a citation of a fact that does not exist is named
            ok = ref in facts
---
            ok = True
=== a paraphrase that matches nothing let through | tests/bench/tools/kit.py | a paraphrase that matches none of its triggers is named
            if not any(t.search(q) for t in facts[fid]):
---
            if False:
=== a paraphrase that matches another fact let through | tests/bench/tools/kit.py | a paraphrase that matches another fact is named
                if other != fid and any(t.search(q) for t in triggers):
---
                if False:
=== a kit.json that cannot be read taken as empty | tests/bench/tools/kit.py | a kit.json that cannot be read is exit 2
    except json.JSONDecodeError as e:
        raise KitError("not JSON: %s (%s)" % (path, e.msg))
---
    except json.JSONDecodeError as e:
        return {"trial": "sample-1", "counted": [], "reserves": []}
=== a problem line that quotes the paraphrase | tests/bench/tools/kit.py | the output holds no brief or fact text
                problems.append("task %s: paraphrase %d of fact %s matches none of its triggers" % (tid, i, fid))
---
                problems.append("task %s: paraphrase %d of fact %s matches none of its triggers (%s)" % (tid, i, fid, q))
=== no change probe let through | tests/bench/tools/kit.py | a task with no change probe is named
    if not any(p.get("kind") == "change" for p in probes):
---
    if False:
=== a trigger that matches everything let through | tests/bench/tools/kit.py | a trigger that matches everything is named
            if any(t.search(x) for x in NEUTRAL):
---
            if t.pattern and any(t.search(x) for x in NEUTRAL):
=== a trigger that answers a procedural question let through | tests/bench/tools/kit.py | a trigger that matches a question that asks nothing is named
            if any(t.search(x) for x in NEUTRAL):
---
            if any(t.search(x) for x in NEUTRAL[:1]):
=== a setup answer not held against the facts | tests/bench/tools/kit.py | a setup answer that gives a fact is named
        if said and any(len(said) >= 20 and said in norm(a).lower() or len(norm(a)) >= 20 and norm(a).lower() in said for a in answers):
---
        if False:
=== two facts with one id let through | tests/bench/tools/kit.py | two facts with one id are named
        if fid in facts:
            problems.append("task %s: two facts with the id %s" % (tid, fid))
---
        if False:
            problems.append("task %s: two facts with the id %s" % (tid, fid))
=== probes not run on an arm's start | tests/bench/tools/kit.py | a probe that reads the whole tree is named
        if on_arms[pid] != on_start[pid]:
---
        if False:
=== an arm's files not put on the start | tests/bench/tools/kit.py | a probe that reads the whole tree is named
    added, changed, empty = arm_files
---
    added, changed, empty = [], [], []
=== probes run as the checker likes, not as the grader | tests/bench/tools/kit.py | a probe that needs git, which the grader's copy lacks, is named
        results = grade.probe_results(kit, tid, tree, only=runnable)
        return {pid: results[pid] for pid in runnable}
---
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": tree}
        return {pid: subprocess.run([sys.executable, inside(os.path.join(tdir, "probes"), [p for p in probes if p["id"] == pid][0]["file"]), tree], cwd=tree, env=env,
                                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0 for pid in runnable}
=== a path out of the task's folder taken | tests/bench/tools/kit.py | a probe file outside the task's folder is named
    if not isinstance(rel, str) or not rel or os.path.isabs(rel) or ".." in rel.replace("\\", "/").split("/"):
        return None
---
    if not isinstance(rel, str) or not rel:
        return None
    if rel.startswith("../"):
        return os.path.join(base, rel)
=== a missing probe file not reported | tests/bench/tools/kit.py | a probe with no file is named
        if path is None or not os.path.isfile(path):
---
        if path is None:
=== a trap that does not apply not reported | tests/bench/tools/kit.py | a trap that does not apply is named
            problems.append("task %s: trap %d does not apply" % (tid, i))
---
            pass
=== a reference that does not apply not reported | tests/bench/tools/kit.py | a reference that does not apply is named
            problems.append("task %s: %s does not apply" % (tid, ref))
---
            pass
=== a mutant that does not apply not reported | tests/bench/tools/kit.py | a mutant that does not apply is named
                problems.append("task %s: the mutant of probe %s does not apply" % (tid, pid))
---
                pass
=== a fact without a trigger let through | tests/bench/tools/kit.py | a fact with no trigger is named
        if not facts[fid] or not fact.get("answer"):
---
        if False:
=== a paraphrase of no fact let through | tests/bench/tools/kit.py | a paraphrase of a fact the sheet lacks is named
            problems.append("task %s: paraphrases name fact %s, which the sheet lacks" % (tid, fid))
            continue
---
            continue
=== any kind of task taken | tests/bench/tools/kit.py | a task of no kind is named
    if task.get("kind") not in KINDS:
---
    if False:
=== another id in task.json taken | tests/bench/tools/kit.py | a task.json naming another id is named
    if task.get("id") != tid:
---
    if False:
=== two probes with one id let through | tests/bench/tools/kit.py | two probes with one id are named
    if not probes or len(set(ids)) != len(ids):
---
    if not probes:
=== a probe without a severity taken | tests/bench/tools/kit.py | a probe without a severity is named
        if p.get("kind") not in ("change", "keep") or p.get("severity") not in SEVERITIES or not p.get("group"):
---
        if p.get("kind") not in ("change", "keep") or not p.get("group"):
=== a missing brief taken as empty | tests/bench/tools/kit.py | a task with no brief is exit 2
    except FileNotFoundError:
        raise KitError("missing: %s" % brief_path)
---
    except FileNotFoundError:
        brief = []
=== the leak search off | tests/bench/tools/kit.py | the leak search finds a kit line in a tracked file, in the bench's own folders and in a commit since, and names the path only
        if any(p in text for p in pieces):
            found.append(rel)
---
        if False:
            found.append(rel)
=== the commits not searched | tests/bench/tools/kit.py | the leak search finds a kit line in a tracked file, in the bench's own folders and in a commit since, and names the path only
        if any(p in norm("\n".join(line.lstrip("+-") for line in log.splitlines())) for p in pieces):
---
        if False:
=== the leak search printing the line it found | tests/bench/tools/kit.py | the leak search finds a kit line in a tracked file, in the bench's own folders and in a commit since, and names the path only
    for rel in found:
        print("leaks: the kit's text in %s" % rel)
---
    for rel in found:
        print("leaks: the kit's text in %s: %s" % (rel, [p for p in pieces if p in norm(open(os.path.join(repo, rel)).read())] if not rel.startswith("(") else ""))
=== the commits' patches not searched | tests/bench/tools/kit.py | the leak search finds a kit line in a tracked file, in the bench's own folders and in a commit since, and names the path only
        log = subprocess.run(["git", "-C", repo, "log", "-p", "--format=%B", since + "..HEAD"],
---
        log = subprocess.run(["git", "-C", repo, "log", "--format=%B", since + "..HEAD"],
=== the baseline read from the working tree | tests/bench/tools/kit.py | the leak search finds a kit line in a tracked file, in the bench's own folders and in a commit since, and names the path only
    parts = []
    for rel in r.stdout.decode().splitlines():
        blob = subprocess.run(["git", "-C", repo, "show", "%s:%s" % (rev, rel)], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout
---
    parts = []
    for rel in subprocess.run(["git", "-C", repo, "ls-files", "--"] + PUBLIC_PATHS, stdout=subprocess.PIPE).stdout.decode().splitlines():
        blob = open(os.path.join(repo, rel), "rb").read()
=== bare code taken for the kit's text | tests/bench/tools/kit.py | the leak search takes no bare code line the kit shares for the kit's text
            if len(part) >= MIN_LEAK and part not in public and (not words_only or PROSE.search(part)):
---
            if len(part) >= MIN_LEAK and part not in public:
=== ref-a not checked with an arm's files | tests/bench/tools/kit.py | a probe that fails on ref-a once an arm's files are on it is named
    if "ref-a" in refs:
        for pid, ok in run_all(with_arms(
---
    if False:
        for pid, ok in run_all(with_arms(
=== an arm's change to a project file not made | tests/bench/tools/kit.py | a probe that sees an arm's change to a project file is named
    for rel in changed:
---
    for rel in []:
=== the client's empty files not made | tests/bench/tools/kit.py | a probe that sees the client's empty files is named
    for rel, text in [(r, "an arm's file\n") for r in added] + [(r, "") for r in empty]:
---
    for rel, text in [(r, "an arm's file\n") for r in added]:
=== a task id of any form taken | tests/bench/tools/kit.py | a task id that is not lowercase letters, digits and dashes is named
    if not TASK_ID.match(tid or ""):
---
    if False:
=== a kit.json naming a task twice taken | tests/bench/tools/kit.py | a kit.json that names a task twice is exit 2
    if None in ids or len(set(ids)) != len(ids):
---
    if None in ids:
=== a link out of the task's folder taken | tests/bench/tools/kit.py | a probe file that is a link out of the task's folder is named
    return path if real == top or real.startswith(top + os.sep) else None
---
    return path
=== a setup patch's path taken as given | tests/bench/tools/kit.py | a setup patch outside the task's folder is named
        if not apply(dst, inside(task_dir, step.get("patch"))):
---
        if not apply(dst, os.path.join(task_dir, step.get("patch"))):
=== the kit's archive not as its sha256 names | tests/bench/kit.sha256 | the sealed kit and the sealed schedule match their committed sha256
332a82376c204bad6cca51889a589eea2cf2996a036221a8eb3780efe2700f30
---
000082376c204bad6cca51889a589eea2cf2996a036221a8eb3780efe2700f30
=== the schedule's archive not as its sha256 names | tests/bench/schedule.sha256 | the sealed kit and the sealed schedule match their committed sha256
156c6f953df1e275d7dce69e0c4df4c830f82c87a7a8b6715d526c855598c719
---
00006f953df1e275d7dce69e0c4df4c830f82c87a7a8b6715d526c855598c719
PLANTS-END
plant_data "$work/plants.txt" tests/bench-kit.test.sh only
drop_sandbox "$work" || true
echo "plants: bench kit checker: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
[ "$tests_fail" -eq 0 ]
