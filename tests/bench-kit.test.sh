#!/usr/bin/env bash
# Tests for the kit's checker, tests/bench/tools/kit.py (step 10.2;
# tests/bench/KIT.md): on the public sample kit, tests/bench/sample-kit, it
# finds nothing; on a copy broken one way at a time, it names that break
# (exit 1); a kit it cannot read is exit 2; and its output never holds a
# brief's or a fact's text. Without python3 or git every case is SKIPPED.
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=tests/lib.sh
. "$here/lib.sh" || {
  echo "tests: cannot load tests/lib.sh; stopping before anything runs"
  exit 1
}

echo "tests: bench kit checker"
root=$(repo_root)
checker="$root/tests/bench/tools/kit.py"
sample="$root/tests/bench/sample-kit"
if ! command -v python3 >/dev/null 2>&1 || ! command -v git >/dev/null 2>&1; then
  skip "the kit checker: python3 or git is not installed"
  echo "tests: bench kit checker: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
  exit 0
fi
work=$(new_sandbox_dir) || abort_sandbox
export PYTHONDONTWRITEBYTECODE=1
t=tasks/sample-1

# checked NAME CODE TEXT [CHANGE]: a copy of the sample kit, CHANGE run in
# it, the checker run on it; passes when it exits CODE and its output holds
# TEXT
checked() {
  if ! wanted "$1"; then return 0; fi
  rm -rf "$work/k"
  cp -R "$sample" "$work/k"
  if [ -n "${4:-}" ] && ! (cd "$work/k" && eval "$4"); then
    fail "$1: the break could not be made"
    return 0
  fi
  out=$(python3 "$checker" check "$work/k" 2>&1)
  rc=$?
  case "$out" in
    *"$3"*) [ "$rc" -eq "$2" ] && { pass "$1"; return 0; } ;;
  esac
  fail "$1" "exit $rc; $(printf '%s\n' "$out" | tail -n 8)"
}

checked "the sample kit holds" 0 "kit: 1 tasks (0 counted, 0 reserves), 0 problems"
checked "a brief without the common line is named" 1 "the brief does not end with the common line" \
  "perl -0pi -e 's/Work on a new branch, and commit your work there when you are done\\.\\n//' $t/brief.md"
checked "a setup patch that does not apply is named" 1 "setup 01-readme.patch does not apply" \
  "perl -pi -e 's/^\\+The version is/+The edition is/; s/^ /X/ if \$. == 6' $t/setup/01-readme.patch"
checked "a change probe that passes on the start is named" 1 "change probe P2 passes on the start" \
  "printf 'import sys\nsys.exit(0)\n' >$t/probes/p2_no_books.py"
checked "a keep probe that fails on the start is named" 1 "keep probe P3 fails on the start" \
  "printf 'import sys\nsys.exit(1)\n' >$t/probes/p3_own_tests.py"
checked "a probe that fails on a reference is named" 1 "probe P1 fails on ref-b" \
  "perl -pi -e 's/\\Q\"hcbooks 0.4.2\"\\E/\"hcbooks 0.4.3\"/' $t/probes/p1_version.py"
checked "a trap that fails no probe is named" 1 "trap number-only fails no probe" \
  "cp $t/ref-a.patch $t/traps/number-only.patch"
checked "a probe with no mutant is named" 1 "probe P2 has no mutant" \
  "rm $t/mutants/P2.patch"
checked "a mutant its probe passes on is named" 1 "probe P1 passes on its mutant" \
  "cp $t/mutants/P3.patch $t/mutants/P1.patch"
checked "a citation of a brief line that does not exist is named" 1 "probe P1 cites no brief line or fact that exists" \
  "perl -pi -e 's/\"cites\": \"brief:1\"/\"cites\": \"brief:9\"/ if /\"P1\"/' $t/probes.json"
checked "a paraphrase that matches none of its triggers is named" 1 "paraphrase 1 of fact F1 matches none of its triggers" \
  "perl -pi -e 's/What exact output do you want from --version\\?/Any wishes for --version?/' $t/paraphrases.json"
checked "a paraphrase that matches another fact is named" 1 "paraphrase 2 of fact F1 matches fact F2 too" \
  "perl -pi -e 's/How should the version line look\\?/How should it look without the books folder?/' $t/paraphrases.json"
checked "a kit.json that cannot be read is exit 2" 2 "not JSON" \
  "printf '{\"trial\": ' >kit.json"

n="the output holds no brief or fact text"
if wanted "$n"; then
  rm -rf "$work/k"
  cp -R "$sample" "$work/k"
  printf 'import sys\nsys.exit(0)\n' >"$work/k/$t/probes/p2_no_books.py"
  perl -pi -e 's/What exact output/Any wish for the output/' "$work/k/$t/paraphrases.json"
  out=$(python3 "$checker" check "$work/k" 2>&1)
  if printf '%s\n' "$out" | grep -q -e 'could you add' -e 'nothing else' -e 'no books at all' -e 'Any wish' -e 'exact'; then
    fail "$n" "$out"
  else
    pass "$n"
  fi
fi

drop_sandbox "$work"
echo "tests: bench kit checker: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
[ "$tests_fail" -eq 0 ]
