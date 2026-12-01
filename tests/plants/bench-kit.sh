#!/usr/bin/env bash
# Plants for tests/bench-kit.test.sh (step 10.2): each break in the kit's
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
        problems.append("task %s: setup %s does not apply" % (tid, os.path.basename(patch)))
---
        pass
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
=== a missing mutant not reported | tests/bench/tools/kit.py | a probe with no mutant is named
                problems.append("task %s: probe %s has no mutant" % (tid, p["id"]))
                continue
---
                continue
=== mutants not run | tests/bench/tools/kit.py | a mutant its probe passes on is named
            elif probe_passes(os.path.join(tdir, "probes", p["file"]), tree):
---
            elif False:
=== a brief citation taken on trust | tests/bench/tools/kit.py | a citation of a brief line that does not exist is named
            ok = ref.isdigit() and 1 <= int(ref) <= len(brief) and brief[int(ref) - 1].strip() != ""
---
            ok = ref.isdigit()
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
PLANTS-END
plant_data "$work/plants.txt" tests/bench-kit.test.sh only
drop_sandbox "$work" || true
echo "plants: bench kit checker: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
[ "$tests_fail" -eq 0 ]
