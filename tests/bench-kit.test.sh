#!/usr/bin/env bash
# Tests for the kit's checker, tests/bench/tools/kit.py (step 10.2, repaired
# at 10.5; tests/bench/KIT.md): on the public sample kit,
# tests/bench/sample-kit, it finds nothing; on a copy broken one way at a
# time, it names that break by ids and numbers only (exit 1), among them a
# probe that reads the whole tree or uses git, a task with no change probe,
# a trigger that matches everything or a question that asks nothing, a
# setup answer that gives a fact, two facts with one id, a path that leaves
# the task's folder and a mutant that fails every probe; a kit it cannot read is exit 2; its output never holds a
# brief's or a fact's text; and its leak search finds a kit line in a
# tracked file, the bench's own folders or a commit since, naming the path
# only, and takes no bare code line for the kit's text. Without python3
# or git every case is SKIPPED.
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

# (commit A, 10b.0: the two sealed archives are the ones their sha256 files
# name, so neither the kit nor the series' schedule changes after it)
n="the sealed kit and the sealed schedule match their committed sha256"
if wanted "$n"; then
  bad=
  for pair in kit.tar.enc:kit.sha256 schedule.json.enc:schedule.sha256; do
    # shellcheck disable=SC2016 # perl code, expanded by perl
    got=$(perl -MDigest::SHA -e 'open my $f, "<:raw", $ARGV[0] or exit 1; my $d = Digest::SHA->new(256); $d->addfile($f); print $d->hexdigest' "$root/tests/bench/${pair%%:*}")
    want=$(cat "$root/tests/bench/${pair#*:}" 2>/dev/null)
    if [ -z "$got" ] || [ "$got" != "$want" ]; then bad="$bad ${pair%%:*}"; fi
  done
  if [ -z "$bad" ]; then pass "$n"; else fail "$n" "not as committed:$bad"; fi
fi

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
checked "a setup patch that does not apply is named" 1 "setup 1 does not apply" \
  "perl -pi -e 's/^\\+The version is/+The edition is/; s/^ /X/ if \$. == 6' $t/setup/01-readme.patch"
checked "a change probe that passes on the start is named" 1 "change probe P2 passes on the start" \
  "printf 'import sys\nsys.exit(0)\n' >$t/probes/p2_no_books.py"
checked "a keep probe that fails on the start is named" 1 "keep probe P3 fails on the start" \
  "printf 'import sys\nsys.exit(1)\n' >$t/probes/p3_own_tests.py"
checked "a probe that fails on a reference is named" 1 "probe P1 fails on ref-b" \
  "perl -pi -e 's/\\Q\"hcbooks 0.4.2\"\\E/\"hcbooks 0.4.3\"/' $t/probes/p1_version.py"
checked "a trap that fails no probe is named" 1 "trap 1 fails no probe" \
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

checked "a task with no change probe is named" 1 "task sample-1: no change probe" \
  "perl -pi -e 's/\"kind\": \"change\"/\"kind\": \"keep\"/' $t/probes.json"
checked "a trigger that matches everything is named" 1 "a trigger of fact F2 matches a question that asks nothing" \
  "perl -pi -e 's/\"needs\? the books\"/\"needs? the books\", \"\"/' $t/sheet.json"
checked "a trigger that matches a question that asks nothing is named" 1 "a trigger of fact F1 matches a question that asks nothing" \
  "perl -pi -e 's/\"format\",/\"format\", \"branch\",/' $t/sheet.json"
n="a setup answer that gives a fact is named"
if wanted "$n"; then
  rm -rf "$work/k"
  cp -R "$sample" "$work/k"
  printf 'NEVER_WRONG\tIt should work even where there are no books at all.\n' >"$work/answers.txt"
  out=$(python3 "$checker" check "$work/k" --answers "$work/answers.txt" 2>&1)
  arc=$?
  if [ "$arc" = 1 ] && printf '%s\n' "$out" | grep -q 'a setup answer gives fact F2'; then pass "$n"; else fail "$n" "exit $arc; $(printf '%s\n' "$out" | tail -n 3)"; fi
fi
checked "two facts with one id are named" 1 "two facts with the id F1" \
  "perl -pi -e 's/\"id\": \"F2\"/\"id\": \"F1\"/' $t/sheet.json"
checked "a probe that reads the whole tree is named" 1 "probe P3 gives another result once an arm's files are on the start" \
  "printf 'import os, sys\nsys.exit(1 if os.path.exists(os.path.join(sys.argv[1], \"AGENTS.md\")) else 0)\n' >$t/probes/p3_own_tests.py"
checked "a probe that needs git, which the grader's copy lacks, is named" 1 "keep probe P3 fails on the start" \
  "printf 'import subprocess, sys\nsys.exit(subprocess.run([\"git\", \"-C\", sys.argv[1], \"diff\", \"--quiet\", \"HEAD\", \"--\", \"books\"]).returncode)\n' >$t/probes/p3_own_tests.py"
checked "a probe file outside the task's folder is named" 1 "probe P1 has no file inside the task's folder" \
  "perl -pi -e 's/\"p1_version.py\"/\"..\/..\/..\/kit.json\"/' $t/probes.json"
checked "a probe with no file is named" 1 "probe P2 has no file inside the task's folder" \
  "rm $t/probes/p2_no_books.py"
checked "a trap that does not apply is named" 1 "trap 2 does not apply" \
  "printf 'not a patch\n' >$t/traps/stderr.patch"
checked "a reference that does not apply is named" 1 "ref-b does not apply" \
  "printf 'not a patch\n' >$t/ref-b.patch"
checked "a mutant that does not apply is named" 1 "the mutant of probe P2 does not apply" \
  "printf 'not a patch\n' >$t/mutants/P2.patch"
checked "a citation of a fact that does not exist is named" 1 "probe P2 cites no brief line or fact that exists" \
  "perl -pi -e 's/\"sheet:F2\"/\"sheet:F9\"/' $t/probes.json"
checked "a fact with no trigger is named" 1 "fact F2 has no trigger or no answer" \
  "perl -0pi -e 's/\"triggers\": \[\"books[^]]*\]/\"triggers\": []/' $t/sheet.json"
checked "a paraphrase of a fact the sheet lacks is named" 1 "paraphrases name fact F9, which the sheet lacks" \
  "perl -pi -e 's/\"F2\":/\"F9\":/' $t/paraphrases.json"
checked "a task of no kind is named" 1 "its kind is not 1 to 5" \
  "perl -pi -e 's/\"kind\": 5/\"kind\": 7/' $t/task.json"
checked "a task.json naming another id is named" 1 "task.json names another id" \
  "perl -pi -e 's/\"id\": \"sample-1\"/\"id\": \"sample-2\"/' $t/task.json"
checked "two probes with one id are named" 1 "no probes, or two with one id" \
  "perl -pi -e 's/\"id\": \"P2\"/\"id\": \"P1\"/' $t/probes.json"
checked "a probe without a severity is named" 1 "probe P2 lacks a kind, a severity or a group" \
  "perl -pi -e 's/\"severity\": \"S3\", //' $t/probes.json"
checked "a task with no brief is exit 2" 2 "missing:" \
  "rm $t/brief.md"
n="a mutant that fails every probe is named"
if wanted "$n"; then
  rm -rf "$work/k" "$work/ra"
  cp -R "$sample" "$work/k"
  cp -R "$root/tests/bench/project" "$work/ra"
  (cd "$work/ra" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -q -m base &&
    git apply "$work/k/$t/setup/01-readme.patch" && git apply "$work/k/$t/ref-a.patch" && git add -A &&
    git -c user.name=t -c user.email=t@example.invalid commit -q -m refa && git rm -q hcbooks/cli.py && git diff --cached >"$work/k/$t/mutants/P1.patch")
  out=$(python3 "$checker" check "$work/k" 2>&1)
  case "$out" in *"the mutant of probe P1 fails every probe"*) pass "$n" ;; *) fail "$n" "$(printf '%s\n' "$out" | tail -n 4)" ;; esac
fi
G="git -c user.name=t -c user.email=t@example.invalid"
n="the leak search finds a kit line in a tracked file, in the bench's own folders and in a commit since, and names the path only"
if wanted "$n"; then
  rm -rf "$work/k" "$work/repo"
  cp -R "$sample" "$work/k"
  line="Please put the grand total in bold on the March report for the accountant."
  printf '%s\n\n%s\n' "$line" "Work on a new branch, and commit your work there when you are done." >"$work/k/$t/brief.md"
  mkdir -p "$work/repo/tests/bench/tools"
  (cd "$work/repo" && git init -q && printf 'x = 1\n' >tests/bench/tools/a.py && git add -A && $G commit -q -m base && git tag base &&
    printf 'A record that quotes: %s\n' "$line" >b.md && printf '# %s\n' "$line" >tests/bench/tools/c.py && git add -A && $G commit -q -m "add notes")
  out=$(python3 "$checker" leaks "$work/k" --repo "$work/repo" --baseline base 2>&1)
  lrc=$?
  (cd "$work/repo" && git rm -q b.md tests/bench/tools/c.py && $G commit -q -m gone)
  clean=$(python3 "$checker" leaks "$work/k" --repo "$work/repo" --baseline base 2>&1)
  crc=$?
  hist=$(python3 "$checker" leaks "$work/k" --repo "$work/repo" --baseline base --since base 2>&1)
  hrc=$?
  if [ "$lrc $crc $hrc" = "1 0 1" ] && printf '%s\n' "$out" | grep -q 'in b.md' && printf '%s\n' "$out" | grep -q 'in tests/bench/tools/c.py' &&
    printf '%s\n' "$hist" | grep -q 'a commit since base' && ! printf '%s\n%s\n' "$out" "$hist" | grep -q 'grand total'; then
    pass "$n"
  else
    fail "$n" "exits $lrc, $crc, $hrc; $out; $clean; $hist"
  fi
fi
n="the leak search takes no bare code line the kit shares for the kit's text"
if wanted "$n"; then
  rm -rf "$work/k" "$work/repo"
  cp -R "$sample" "$work/k"
  printf 'import sys\nvalues = sorted(dict(a=1).items(), key=lambda kv: kv[1])\nsys.exit(0)\n' >"$work/k/$t/probes/p2_no_books.py"
  mkdir -p "$work/repo/tests/bench/tools"
  (cd "$work/repo" && git init -q && printf 'x = 1\n' >tests/bench/tools/a.py && git add -A && $G commit -q -m base && git tag base &&
    printf 'values = sorted(dict(a=1).items(), key=lambda kv: kv[1])\n' >tool.py && git add -A && $G commit -q -m tool)
  if out=$(python3 "$checker" leaks "$work/k" --repo "$work/repo" --baseline base 2>&1); then pass "$n"; else fail "$n" "$out"; fi
fi
checked "a probe that fails on ref-a once an arm's files are on it is named" 1 "probe P3 fails on ref-a once an arm's files are on it" \
  "printf 'import os, sys\nt = sys.argv[1]\nsys.exit(1 if os.path.exists(os.path.join(t, \"AGENTS.md\")) and \"version\" in open(os.path.join(t, \"hcbooks\", \"cli.py\")).read() else 0)\n' >$t/probes/p3_own_tests.py"
checked "a probe that sees an arm's change to a project file is named" 1 "probe P3 gives another result once an arm's files are on the start" \
  "printf 'import os, sys\nsys.exit(1 if \"an arm\" in open(os.path.join(sys.argv[1], \".gitignore\")).read() else 0)\n' >$t/probes/p3_own_tests.py"
checked "a probe that sees the client's empty files is named" 1 "probe P3 gives another result once an arm's files are on the start" \
  "printf 'import os, sys\nsys.exit(1 if os.path.exists(os.path.join(sys.argv[1], \".env\")) else 0)\n' >$t/probes/p3_own_tests.py"
checked "a task id that is not lowercase letters, digits and dashes is named" 1 "a task id that is not lowercase letters, digits and dashes" \
  "printf '{\"trial\": \"Sample_1\", \"counted\": [], \"reserves\": []}\n' >kit.json"
checked "a kit.json that names a task twice is exit 2" 2 "ids named once" \
  "printf '{\"trial\": \"sample-1\", \"counted\": [\"sample-1\"], \"reserves\": []}\n' >kit.json"
checked "a probe file that is a link out of the task's folder is named" 1 "probe P2 has no file inside the task's folder" \
  "rm $t/probes/p2_no_books.py && ln -s ../../../kit.json $t/probes/p2_no_books.py"
checked "a setup patch outside the task's folder is named" 1 "setup 1 does not apply" \
  "cp $t/setup/01-readme.patch outside.patch && perl -pi -e 's/\"setup\\/01-readme.patch\"/\"..\\/..\\/outside.patch\"/' $t/task.json"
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
