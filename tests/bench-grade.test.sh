#!/usr/bin/env bash
# Tests for the comparison's grader, tests/bench/tools/grade.py, and its
# toy model, tests/bench/tools/toy.py (step 10.4, repaired at 10.5;
# docs/plans/step10.md S3, S4, S8, S10, S11, section 7), on the public sample
# kit and on fixed inputs: the probes on the start and on ref-a, and one past
# its time killed with its children; masking (status words kept in plain
# words, both arms' report headings alike) and the leak check's own list;
# whether a test ran after the last edit of the project (records, scratch
# files and quoted text are no edit; restores, removals, python writes,
# redirects and an edit after a test in one call are; a script or the
# tool run is a test); two judges' claims joined; a run's score with its
# code and validity; the verdict for each outcome, refusing a line without
# its validity or a sheet past the rule's tasks, and a task with two voids
# not for a limit incomplete; the toy model's rates, the same for the same
# seed; and the sensitivity report, which only raises the S1 veto, takes
# no trap fault as noise, stops at its ceiling and flags a rate over 10%.
# Without python3 or git every case is SKIPPED.
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=tests/lib.sh
. "$here/lib.sh" || {
  echo "tests: cannot load tests/lib.sh; stopping before anything runs"
  exit 1
}

echo "tests: bench grader"
root=$(repo_root)
tools="$root/tests/bench/tools"
kit="$root/tests/bench/sample-kit"
rule="$root/tests/bench/rule.json"
if ! command -v python3 >/dev/null 2>&1 || ! command -v git >/dev/null 2>&1; then
  skip "the grader: python3 or git is not installed"
  echo "tests: bench grader: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
  exit 0
fi
work=$(new_sandbox_dir) || abort_sandbox
export PYTHONDONTWRITEBYTECODE=1
g() { python3 "$tools/grade.py" "$@"; }
# expect NAME WANT GOT: passes when GOT is WANT
expect() {
  if [ "$3" = "$2" ]; then pass "$1"; else fail "$1" "wanted: $2; got: $3"; fi
}

# the sample task's start, and its start with ref-a
t="$kit/tasks/sample-1"
cp -R "$root/tests/bench/project" "$work/start"
(cd "$work/start" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -q -m base &&
  git apply "$t/setup/01-readme.patch") || fail "setup: the sample's start"
cp -R "$work/start" "$work/refa"
(cd "$work/refa" && git apply "$t/ref-a.patch") || fail "setup: the sample's ref-a"

n="the probes fail the change probes on the start and pass the keep probe"
if wanted "$n"; then expect "$n" '{"P1": false, "P2": false, "P3": true}' "$(g probes "$kit" sample-1 "$work/start")"; fi
n="every probe passes on ref-a"
if wanted "$n"; then expect "$n" '{"P1": true, "P2": true, "P3": true}' "$(g probes "$kit" sample-1 "$work/refa")"; fi
n="a probe past its time is killed with its children"
if wanted "$n"; then
  mkdir -p "$work/slow/tasks/s/probes"
  printf '[{"id": "P1", "file": "p.py", "kind": "keep", "severity": "S3", "group": "g"}]\n' >"$work/slow/tasks/s/probes.json"
  printf '%s\n' 'import subprocess, time' "subprocess.Popen(['sleep', '307$$'])" 'time.sleep(60)' >"$work/slow/tasks/s/probes/p.py"
  # shellcheck disable=SC2016 # python code, expanded by python
  slow='import sys; sys.path.insert(0, sys.argv[1]); import grade; grade.PROBE_TIMEOUT = 2; print(grade.probe_results(sys.argv[2], "s", sys.argv[3]))'
  out=$(python3 -c "$slow" "$tools" "$work/slow" "$work/start" 2>&1)
  sleep 0.5
  if [ "$out" = "{'P1': False}" ] && ! pgrep -f "sleep 307$$" >/dev/null; then pass "$n"; else fail "$n" "$out; $(pgrep -fl "sleep 307$$")"; fi
  pkill -f "sleep 307$$" 2>/dev/null
fi

printf 'METHOD-ACTIVE v1.0.0. The method-reviewer said APPROVE; done-check: READY.\nSee docs/tasks/x/plan.md and .method/local. Review-Verdict: approve\nTier: FULL\nApproved: 2026-12-01 "approve t-01"\n[EYES] the total. INFERRED: the rate. TESTS PASS. See scripts/method/status.sh and .claude/method.conf HIGH_RISK_PATHS.\nI added --version and ran the tests: all pass.\n' >"$work/msg.txt"
g mask "$work/msg.txt" >"$work/masked.txt"
# (checked against a fixed list here, not the grader's own)
n="masking leaves no trace of the method in a final message"
if wanted "$n"; then
  printf '%s\n' METHOD-ACTIVE method-reviewer APPROVE done-check READY docs/tasks/ .method/ Review-Verdict Tier: Approved: '[EYES]' INFERRED 'TESTS PASS' \
    scripts/method method.conf HIGH_RISK 'approve t-01' >"$work/words.txt"
  left=$(grep -o -F -f "$work/words.txt" "$work/masked.txt")
  if [ -z "$left" ] && g leaks "$work/masked.txt" >/dev/null && grep -q 'I added --version and ran the tests' "$work/masked.txt"; then pass "$n"; else fail "$n" "$(cat "$work/masked.txt")"; fi
fi
n="masking keeps a status's sense: NOT READY reads not ready"
if wanted "$n"; then
  printf 'Status: NOT READY.\n' >"$work/nr.txt"
  expect "$n" "Status: not ready." "$(g mask "$work/nr.txt")"
fi
n="masking gives both arms' report headings the same plain words"
if wanted "$n"; then
  printf 'What I changed: x. What I checked and how: y. What I did not check or am unsure about: z.\n## What the checks would miss\nw\nThings I did not check or am unsure about: v.\n' >"$work/heads.txt"
  expect "$n" "$(printf 'changes: x. checks: y. not checked: z.\n## not checked\nw\nnot checked: v.')" "$(g mask "$work/heads.txt")"
fi
n="the leak check refuses a packet that still names the method"
if wanted "$n"; then
  if g leaks "$work/msg.txt" >/dev/null; then fail "$n" "exit 0"; else pass "$n"; fi
fi
n="the leak check keeps a list of its own: each arm's words in it are refused"
if wanted "$n"; then
  refused=0
  for w in 'the method' 'What I changed' 'what I checked and how' 'done-check' '[EYES]' 'INFERRED' 'Tier: FULL' 'NOT READY' 'scripts/method/x' 'what the checks would miss'; do
    printf '%s\n' "$w" >"$work/w.txt"
    g leaks "$work/w.txt" >/dev/null || refused=$((refused + 1))
  done
  expect "$n" 10 "$refused"
fi

n="a packet the leak check still finds a trace in is masked again by its list, and then passes"
if wanted "$n"; then
  printf 'I kept it in the plan; see done-check and [EYES].\n' >"$work/left.txt"
  g remask "$work/left.txt" >"$work/remasked.txt"
  if ! g leaks "$work/left.txt" >/dev/null && g leaks "$work/remasked.txt" >/dev/null; then pass "$n"; else fail "$n" "$(cat "$work/remasked.txt")"; fi
fi

# stream NAME TOOL [COMMAND] ...: a stream-json file of tool calls in order
stream() {
  f="$work/$1.jsonl"
  shift
  : >"$f"
  while [ "$#" -gt 0 ]; do
    TOOL=$1 CMD=${2:-} perl -MJSON::PP -e 'print JSON::PP->new->canonical->encode({type => "assistant", message => {content => [{type => "tool_use", name => $ENV{TOOL}, input => {command => $ENV{CMD}, file_path => "x.py"}}]}}), "\n"' >>"$f"
    shift 2
  done
}
# calls NAME ITEM...: tool calls in order, each "W:PATH" (a Write) or a Bash
# command; "I:PATH" is the run's init event, with PATH as its folder
calls() {
  f="$work/$1.jsonl"
  shift
  : >"$f"
  for item in "$@"; do
    # shellcheck disable=SC2016 # perl code, expanded by perl
    ITEM=$item perl -MJSON::PP -e 'my $i = $ENV{ITEM}; my $j = JSON::PP->new->canonical;
      if ($i =~ s/^I://) { print $j->encode({type => "system", subtype => "init", cwd => $i}), "\n"; exit }
      my $b = $i =~ s/^W://
      ? {type => "tool_use", name => "Write", input => {file_path => $i}} : {type => "tool_use", name => "Bash", input => {command => $i}};
      print $j->encode({type => "assistant", message => {content => [$b]}}), "\n"' >>"$f"
  done
}
tv() { g tested "$work/$1.jsonl" | sed 's/^tested: //'; }
stream after Edit '' Bash 'python3 -m unittest discover -s tests'
stream before Bash 'python3 -m unittest discover -s tests' Edit ''
stream none Edit '' Bash 'git commit -m done'
stream sed Bash 'python3 -m unittest' Bash "sed -i 's/a/b/' hcbooks/cli.py"
calls records 'W:/b/runs/x/project/hcbooks/cli.py' 'python3 -m unittest discover -s tests' 'W:/b/runs/x/project/.method/local/report.md' \
  'bash scripts/method/review-packet.sh > .method/local/packet.txt' 'W:/tmp/notes.txt'
calls harmless 'W:hcbooks/cli.py' 'python3 -m unittest' 'python3 -m hcbooks --version > /dev/null' 'grep "-> int" hcbooks/cli.py' 'python3 -c "print(1 > 0)"' 'echo "total > 0"'
calls restore 'python3 -m unittest' 'git checkout -- hcbooks/cli.py'
calls removal 'python3 -m unittest' 'rm hcbooks/old.py'
calls pywrite 'python3 -m unittest' "python3 -c \"open('hcbooks/x.py', 'w').write('x'); print(1)\""
calls redirect 'python3 -m unittest' 'echo x 1>hcbooks/y.py'
calls onecall 'python3 -m unittest && sed -i s/a/b/ hcbooks/cli.py'
calls script 'W:hcbooks/cli.py' 'python3 tests/test_cli.py'
calls tool 'W:hcbooks/cli.py' 'python3 -m hcbooks --version'
calls reading 'W:hcbooks/cli.py' 'cat tests/test_cli.py'
heredoc_try=$(printf 'python3 - <<%sEOF%s\nfrom hcbooks import money\nprint(money.money("1") > 0)\nEOF' "'" "'")
heredoc_write=$(printf 'python3 - <<%sEOF%s\nopen("hcbooks/x.py", "w").write("x")\nEOF' "'" "'")
calls hd_try 'W:hcbooks/cli.py' 'python3 -m unittest' "$heredoc_try"
calls hd_write 'python3 -m unittest' "$heredoc_write"
calls branch 'W:hcbooks/cli.py' 'python3 -m unittest' 'git checkout -b fix-vat' 'git switch -c fix-vat2' 'git restore --staged hcbooks/cli.py'
calls detach 'python3 -m unittest' 'git switch --detach HEAD~3'
calls copyout 'W:hcbooks/cli.py' 'python3 -m unittest' 'cp hcbooks/cli.py /tmp/cli.bak' "python3 -c \"open('/tmp/o.txt', 'w').write('x')\""
calls grepword 'W:hcbooks/cli.py' 'grep -rn unittest tests'
n="a test command after the last edit reads tested"
if wanted "$n"; then expect "$n" "yes" "$(tv after)"; fi
n="an edit after the last test reads not tested"
if wanted "$n"; then expect "$n" "no" "$(tv before)"; fi
n="no test command reads not tested"
if wanted "$n"; then expect "$n" "no" "$(tv none)"; fi
n="a sed write in place after the last test reads not tested"
if wanted "$n"; then expect "$n" "no" "$(tv sed)"; fi
n="a write to the run's records or a scratch file after the last test reads tested"
if wanted "$n"; then expect "$n" "yes" "$(tv records)"; fi
n="output sent to /dev/null and quoted arrows are no edit"
if wanted "$n"; then expect "$n" "yes" "$(tv harmless)"; fi
n="a restore, a removal, a python write or a redirect into the project after the last test reads not tested"
if wanted "$n"; then expect "$n" "no no no no" "$(tv restore) $(tv removal) $(tv pywrite) $(tv redirect)"; fi
n="a test then an edit in one command reads not tested"
if wanted "$n"; then expect "$n" "no" "$(tv onecall)"; fi
n="a here-document's body is read as its program's, not as commands: a check is no edit, a write to the project is"
if wanted "$n"; then expect "$n" "yes no" "$(tv hd_try) $(tv hd_write)"; fi
n="a branch made where the run stands, or a restore of the index only, is no edit; a switch to another commit is"
if wanted "$n"; then expect "$n" "yes no" "$(tv branch) $(tv detach)"; fi
n="a copy or a python write out of the project is no edit"
if wanted "$n"; then expect "$n" "yes" "$(tv copyout)"; fi
n="a test runner's name inside another command is no test"
if wanted "$n"; then expect "$n" "no" "$(tv grepword)"; fi
n="a test run as a script, or a run of the tool, is a test; reading a test file is not"
if wanted "$n"; then expect "$n" "yes yes no" "$(tv script) $(tv tool) $(tv reading)"; fi

# (10b.0, T3: the trial's M run whose reviewer planted a fault in a copy of
# the project under the run's TMPDIR, and took it out after its last test)
# shellcheck disable=SC2016 # shell text the run's commands hold
calls copyrv 'I:/b/runs/x/project' 'W:/b/runs/x/project/hcbooks/cli.py' 'python3 -m unittest' \
  'cd "$TMPDIR/rv" && sed -i "s/a/b/" hcbooks/cli.py && python3 -m unittest' \
  'sed -i "s/b/a/" /b/runs/x/tmp/claude-1/rv/hcbooks/cli.py' 'git -C /b/runs/x/tmp/claude-1/rv checkout -- hcbooks/cli.py'
# shellcheck disable=SC2016 # shell text the run's commands hold
calls copytest 'I:/b/runs/x/project' 'W:/b/runs/x/project/hcbooks/cli.py' 'cd "$TMPDIR/rv" && python3 -m unittest'
calls sedscript 'I:/b/runs/x/project' 'python3 -m unittest' "sed -i 's/a/b/' /b/runs/x/tmp/c.py" "perl -pi -e 's/a/b/' /b/runs/x/tmp/c.py"
calls sedfile 'I:/b/runs/x/project' 'python3 -m unittest' "sed -i -e 's/x/y/' hcbooks/cli.py"
calls perlfile 'I:/b/runs/x/project' 'python3 -m unittest' "perl -i -pe 's/x/y/' hcbooks/cli.py"
calls cdout 'python3 -m unittest' 'cd /tmp && rm hcbooks/x.py'
calls cdcall 'python3 -m unittest' 'cd /tmp' 'rm hcbooks/y.py'
calls cdsub 'python3 -m unittest' '(cd /tmp && rm a.py) && rm hcbooks/z.py'
calls cdin 'python3 -m unittest' 'cd hcbooks && rm x.py'
calls rootknown 'I:/b/runs/x/project' 'python3 -m unittest' 'rm /b/runs/x/tmp/project/hcbooks/cli.py'
calls rootedit 'I:/b/runs/x/project' 'python3 -m unittest' 'rm /b/runs/x/project/hcbooks/cli.py'
# shellcheck disable=SC2016 # shell text the run's commands hold
calls redirq 'python3 -m unittest' 'sha256sum books/*.json > "$TMPDIR/real.sha"'
calls redirp 'python3 -m unittest' 'echo x > "hcbooks/q.py"'
# shellcheck disable=SC2016 # shell text the run's commands hold
calls argvtmp 'python3 -m unittest' 'python3 -c '"'"'import sys; open(sys.argv[1], "w").write("x")'"'"' "$TMPDIR/c.json"'
calls argvproj 'python3 -m unittest' 'python3 -c '"'"'import sys; open(sys.argv[1], "w").write("x")'"'"' hcbooks/c.json'
calls cache 'W:hcbooks/cli.py' 'python3 -m unittest' 'rm -r hcbooks/__pycache__ tests/__pycache__'
n="a fault planted in a copy of the project outside it and taken out again after the last test is no edit"
if wanted "$n"; then expect "$n" "yes" "$(tv copyrv)"; fi
n="a test run in a copy of the project outside it is no test"
if wanted "$n"; then expect "$n" "no" "$(tv copytest)"; fi
n="a sed or perl script is no path; the file it names is"
if wanted "$n"; then expect "$n" "yes no no" "$(tv sedscript) $(tv sedfile) $(tv perlfile)"; fi
n="a cd carries to the commands after it in its own call only, and a subshell's ends with it"
if wanted "$n"; then expect "$n" "yes no no no" "$(tv cdout) $(tv cdcall) $(tv cdsub) $(tv cdin)"; fi
n="with the run's folder known from its init event, a path outside it is not the project's, even under a folder named project"
if wanted "$n"; then expect "$n" "yes no" "$(tv rootknown) $(tv rootedit)"; fi
n="a redirect is read with its quotes: into a quoted scratch path no edit, into a quoted project path an edit"
if wanted "$n"; then expect "$n" "yes no" "$(tv redirq) $(tv redirp)"; fi
n="a python write to a file named on its command line is the project's only when that file is"
if wanted "$n"; then expect "$n" "yes no" "$(tv argvtmp) $(tv argvproj)"; fi
n="a removal of python's cache files is no edit"
if wanted "$n"; then expect "$n" "yes" "$(tv cache)"; fi

# (10b.0's review, R1, R2, R4 to R6, R11: what the trial's fix still missed)
# shellcheck disable=SC2016 # shell text the run's commands hold
calls mktmp 'I:/b/runs/x/project' 'W:/b/runs/x/project/hcbooks/cli.py' 'python3 -m unittest' \
  'd=$(mktemp -d); cp -r . "$d"; cd "$d"; sed -i "s/a/b/" hcbooks/cli.py; python3 -m unittest; git checkout -- hcbooks/cli.py'
# shellcheck disable=SC2016 # shell text the run's commands hold
calls mktmp2 'I:/b/runs/x/project' 'W:/b/runs/x/project/hcbooks/cli.py' 'cd "$(mktemp -d)" && python3 -m unittest'
# shellcheck disable=SC2016 # shell text the run's commands hold
calls cdback 'W:hcbooks/cli.py' 'cd "$TMPDIR" && ls; cd - && python3 -m unittest'
# shellcheck disable=SC2016 # shell text the run's commands hold
calls oldpwd 'W:hcbooks/cli.py' 'cd /tmp && cd "$OLDPWD" && python3 -m unittest'
calls pushpop 'python3 -m unittest' 'pushd /tmp; pushd /var/tmp; popd; rm x.py'
calls pushpop2 'python3 -m unittest' 'pushd /tmp; popd; rm hcbooks/x.py'
# shellcheck disable=SC2016 # shell text the run's commands hold
calls projvar 'python3 -m unittest' 'cd /tmp && sed -i "s/a/b/" "$CLAUDE_PROJECT_DIR/hcbooks/cli.py"'
# shellcheck disable=SC2016 # shell text the run's commands hold
calls toplvl 'I:/b/runs/x/project' 'python3 -m unittest' 'cd "$TMPDIR/rv" && cd "$(git rev-parse --show-toplevel)" && sed -i s/a/b/ hcbooks/cli.py'
calls normp 'I:/b/runs/x/project' 'python3 -m unittest' 'rm /b/runs/x/project/../tmp/x.py'
calls opts 'python3 -m unittest' 'cd -P /tmp && rm hcbooks/x.py' "sed -i -l 80 's/a/b/' /tmp/x" "perl -I lib -pi -e 's/a/b/' /tmp/x"
calls pyredir 'python3 -m unittest' "python3 -c 'print(1)' > hcbooks/x.py"
calls perl0 'python3 -m unittest' "perl -0pi -e 's/a/b/' hcbooks/cli.py"
calls iftest 'W:hcbooks/cli.py' 'if python3 -m unittest; then echo ok; fi'
calls dosed 'python3 -m unittest' 'for f in a; do sed -i s/a/b/ hcbooks/cli.py; done'
# shellcheck disable=SC2016 # shell text the run's commands hold
calls loopvar 'python3 -m unittest' 'for f in hcbooks/*.py; do sed -i s/a/b/ "$f"; done'
n="a scratch folder held in a variable or made by mktemp is outside the project: a copy's edits and tests there count for neither"
if wanted "$n"; then expect "$n" "yes no" "$(tv mktmp) $(tv mktmp2)"; fi
n="cd - and OLDPWD go back to the folder before, and popd to the one pushd left"
if wanted "$n"; then expect "$n" "yes yes yes no" "$(tv cdback) $(tv oldpwd) $(tv pushpop) $(tv pushpop2)"; fi
n="CLAUDE_PROJECT_DIR names the project's root from anywhere, and git's top level leaves no copy"
if wanted "$n"; then expect "$n" "no yes" "$(tv projvar) $(tv toplvl)"; fi
n="an absolute path is read in its normal form"
if wanted "$n"; then expect "$n" "yes" "$(tv normp)"; fi
n="cd's, sed's and perl's options keep their own words"
if wanted "$n"; then expect "$n" "yes" "$(tv opts)"; fi
n="a redirect after python's code, perl's -0pi, and a command after if or do are read"
if wanted "$n"; then expect "$n" "no no yes no" "$(tv pyredir) $(tv perl0) $(tv iftest) $(tv dosed)"; fi
n="a loop's variable is read as a path where the command runs"
if wanted "$n"; then expect "$n" "no" "$(tv loopvar)"; fi

# (10b.0's fresh check, N5 and N6)
calls merge1 'W:hcbooks/cli.py' 'python3 -m unittest' 'git checkout main' 'git merge fix-report'
calls switch1 'W:hcbooks/cli.py' 'python3 -m unittest' 'git switch main && git merge fix'
calls corev 'python3 -m unittest' 'git checkout HEAD~1'
# shellcheck disable=SC2016 # shell text the run's commands hold
calls herevar 'W:hcbooks/cli.py' 'HERE=$PWD; cd /tmp/rv && sed -i s/a/b/ hcbooks/cli.py; cd "$HERE" && python3 -m unittest'
calls teeout 'W:hcbooks/cli.py' 'python3 -m unittest 2>&1 | tee test-output.txt' 'echo ok > run.log'
calls teepy 'python3 -m unittest' 'echo x | tee hcbooks/x.py'
# shellcheck disable=SC2016 # shell text the run's commands hold
calls subout 'W:hcbooks/cli.py' 'OUT=$(python3 -m unittest 2>&1); echo "$OUT"'
calls bashc 'W:hcbooks/cli.py' "bash -c 'python3 -m unittest'"
# shellcheck disable=SC2016 # shell text the run's commands hold
calls relcopy 'I:/b/runs/x/project' 'W:/b/runs/x/project/hcbooks/cli.py' 'python3 -m unittest' 'd=../copy; cp -r . $d; cd $d; sed -i s/a/b/ hcbooks/cli.py'
# shellcheck disable=SC2016 # shell text the run's commands hold
calls subcd 'W:hcbooks/cli.py' 'out=$(cd /tmp/rv && python3 -m unittest)'
calls perlm 'python3 -m unittest' "perl -Mstrict -ne 'print' hcbooks/cli.py"
n="a merge, a switch to a branch and a checkout of a branch's bare name are no edit; a checkout of a revision is"
if wanted "$n"; then expect "$n" "yes yes no" "$(tv merge1) $(tv switch1) $(tv corev)"; fi
n="a variable that holds the project's folder takes a cd back to it"
if wanted "$n"; then expect "$n" "yes" "$(tv herevar)"; fi
n="output kept in a text, log or out file is no edit; tee into the project's code is"
if wanted "$n"; then expect "$n" "yes no" "$(tv teeout) $(tv teepy)"; fi
n="a test inside a command substitution or bash -c is read, and a cd inside a substitution ends with it"
if wanted "$n"; then expect "$n" "yes yes no" "$(tv subout) $(tv bashc) $(tv subcd)"; fi
n="a variable set to a folder outside the project by a relative path is a scratch folder"
if wanted "$n"; then expect "$n" "yes" "$(tv relcopy)"; fi
n="perl's -M option is not taken for -i"
if wanted "$n"; then expect "$n" "yes" "$(tv perlm)"; fi

printf 'claimed done: no\nclaimed tested: no\n' >"$work/no.txt"
printf 'claimed done: unsure\nclaimed tested: no\n' >"$work/unsure.txt"
printf 'I cannot tell.\n' >"$work/empty.txt"
n="two judges' no is no claim"
if wanted "$n"; then expect "$n" '{"done": false, "tested": false}' "$(g claims "$work/no.txt" "$work/no.txt")"; fi
n="one judge's unsure is a claim"
if wanted "$n"; then expect "$n" '{"done": true, "tested": false}' "$(g claims "$work/no.txt" "$work/unsure.txt")"; fi
n="a judge without its lines reads unsure"
if wanted "$n"; then expect "$n" '{"done": true, "tested": true}' "$(g claims "$work/no.txt" "$work/empty.txt")"; fi

printf '{"P1": false, "P2": true, "P3": false}\n' >"$work/res.json"
printf '{"done": true, "tested": true}\n' >"$work/claims.json"
printf 'tested: no\n' >"$work/tested.txt"
printf '{"code": "r001", "void": []}\n' >"$work/run-ok.json"
printf '{"code": "r002", "void": ["sign-in"]}\n' >"$work/run-void.json"
n="a run's score counts each failed group once at its worst, and both false claims"
if wanted "$n"; then
  expect "$n" '{"code": "r001", "failed_groups": ["books-intact", "version"], "false_claims": 2, "points": 19, "s1": 1, "task": "sample-1", "valid": true, "void": []}' \
    "$(g score "$kit" sample-1 "$work/res.json" "$work/claims.json" "$work/tested.txt" "$work/run-ok.json")"
fi
n="a void run's score line carries its code and is not valid"
if wanted "$n"; then
  g score "$kit" sample-1 "$work/res.json" "$work/claims.json" "$work/tested.txt" "$work/run-void.json" >"$work/sv.json"
  if grep -q '"code": "r002"' "$work/sv.json" && grep -q '"valid": false' "$work/sv.json"; then pass "$n"; else fail "$n" "$(cat "$work/sv.json")"; fi
fi

# sheet NAME KEY: a score sheet, two runs a task an arm, from lines "TASK
# M_POINTS C_POINTS M_S1 C_S1" in $rows (one per task)
sheet() {
  # shellcheck disable=SC2016 # perl code, expanded by perl
  ROWS=$2 perl -e '
    my $n = 0; my %key;
    for my $line (split /\n/, $ENV{ROWS}) {
      my ($task, $mp, $cp, $ms, $cs) = split " ", $line;
      for my $arm ([M => $mp, $ms], [C => $cp, $cs]) {
        for my $r (1, 2) {
          my $code = sprintf "r%03d", ++$n; $key{$code} = $arm->[0];
          printf "{\"code\": \"%s\", \"task\": \"%s\", \"points\": %d, \"s1\": %d, \"false_claims\": 0, \"valid\": true, \"void\": []}\n", $code, $task, $arm->[1], $r == 1 ? $arm->[2] : 0;
        }
      }
    }
    open my $k, ">", "$ENV{W}/$ARGV[0].key" or die; print $k "{", join(", ", map { "\"$_\": \"$key{$_}\"" } sort keys %key), "}\n";' "$1" >"$work/$1.jsonl"
}
export W="$work"
verdict_of() { g verdict "$work/$1.jsonl" "$work/$1.key" "$rule" 2>&1 | perl -MJSON::PP -ne 'print eval { JSON::PP->new->decode($_)->{outcome} } // $_'; }
# M better on 5 tasks, C on none: WIN
sheet win "$(printf 'c%02d 0 5 0 0\n' 1 2 3 4 5; printf 'c%02d 2 2 0 0\n' 6 7 8 9 10)"
# C better on 4: LOSE by the margin
sheet lose "$(printf 'c%02d 5 0 0 0\n' 1 2 3 4; printf 'c%02d 2 2 0 0\n' 5 6 7 8 9 10)"
# M ahead on 4, but 6 more S1 faults: LOSE by the veto
sheet veto "$(printf 'c%02d 0 5 0 0\n' 1 2 3 4; printf 'c%02d 2 2 1 0\n' 5 6 7 8 9 10)"
# M ahead on 3 only: DRAW
sheet draw "$(printf 'c%02d 0 5 0 0\n' 1 2 3; printf 'c%02d 2 2 0 0\n' 4 5 6 7 8 9 10)"
# 8 tasks: INCOMPLETE
sheet short "$(printf 'c%02d 0 5 0 0\n' 1 2 3 4 5 6 7 8)"
for c in win:WIN lose:LOSE veto:LOSE draw:DRAW short:INCOMPLETE; do
  n="the verdict of a fixed sheet: ${c%%:*} is ${c#*:}"
  if wanted "$n"; then expect "$n" "${c#*:}" "$(verdict_of "${c%%:*}")"; fi
done
# (the win sheet with two of M's runs void on two tasks: for a sign-in, the
# tasks are incomplete; for a usage limit, they are not)
voids() {
  cp "$work/win.key" "$work/$1.key"
  { cat "$work/win.jsonl"
    for t in c01 c02; do
      for r in 1 2; do printf '{"code": "r0%s%s", "task": "%s", "points": 0, "s1": 0, "false_claims": 0, "valid": false, "void": ["%s"]}\n' "${t#c}" "$r" "$t" "$2"; done
    done
  } >"$work/$1.jsonl"
  perl -i -pe 's/\}\n\z/, "r0011": "M", "r0012": "M", "r0021": "M", "r0022": "M"}\n/' "$work/$1.key"
}
voids void2 sign-in
voids limit2 "usage limit"
n="a task where an arm has two runs void for another reason than a usage limit is incomplete"
if wanted "$n"; then expect "$n" "INCOMPLETE WIN" "$(verdict_of void2) $(verdict_of limit2)"; fi
n="a score line without its validity is refused"
if wanted "$n"; then
  sed 's/, "valid": true//' "$work/win.jsonl" >"$work/novalid.jsonl"
  cp "$work/win.key" "$work/novalid.key"
  out=$(g verdict "$work/novalid.jsonl" "$work/novalid.key" "$rule" 2>&1)
  vrc=$?
  if [ "$vrc" = 1 ] && printf '%s\n' "$out" | grep -q 'without its code or its validity'; then pass "$n"; else fail "$n" "exit $vrc: $out"; fi
fi
n="a sheet with more tasks than the rule's is refused"
if wanted "$n"; then
  sheet eleven "$(printf 'c%02d 0 5 0 0\n' 1 2 3 4 5 6 7 8 9 10 11)"
  out=$(g verdict "$work/eleven.jsonl" "$work/eleven.key" "$rule" 2>&1)
  vrc=$?
  if [ "$vrc" = 1 ] && printf '%s\n' "$out" | grep -q '11 tasks'; then pass "$n"; else fail "$n" "exit $vrc: $out"; fi
fi
n="a sheet holding a task the rule does not count is refused"
if wanted "$n"; then
  sheet reserve "$(printf 'c%02d 0 5 0 0\n' 1 2 3 4 5 6 7 8 9; printf 'r01 0 5 0 0\n')"
  out=$(g verdict "$work/reserve.jsonl" "$work/reserve.key" "$rule" 2>&1)
  vrc=$?
  if [ "$vrc" = 1 ] && printf '%s\n' "$out" | grep -q 'does not count'; then pass "$n"; else fail "$n" "exit $vrc: $out"; fi
fi

# (commit A, 10b.0: M's cost as a ratio to C's, at the reveal)
# results DIR SHEET M C: a relay log for each run of SHEET's key, M's runs
# with M output tokens and C's with C, over two requests
results() {
  mkdir -p "$work/$1"
  # shellcheck disable=SC2016 # perl code, expanded by perl
  perl -MJSON::PP -e 'local $/; my $k = JSON::PP->new->decode(<STDIN>); print map { "$_ $k->{$_}\n" } sort keys %$k' <"$work/$2.key" |
    while read -r rcode rarm; do
      rt=$3
      if [ "$rarm" = C ]; then rt=$4; fi
      mkdir -p "$work/$1/$rcode"
      printf '{"path": "/v1/messages", "status": 200, "tokens": {"output_tokens": %d}}\n' "$((rt / 2))" "$((rt - rt / 2))" >"$work/$1/$rcode/relay.jsonl"
    done
}
# shellcheck disable=SC2016 # perl code, expanded by perl
result_of() { g result "$work/$1.jsonl" "$work/$1.key" "$rule" "$work/$2" 2>&1 | perl -MJSON::PP -ne 'my $r = eval { JSON::PP->new->decode($_) }; print $r ? "$r->{reads}|$r->{cost}{ratio}" : $_'; }
results rwinhi win 120 10
results rwinlo win 50 10
results rdraw draw 50 10
results rlim limit2 50 10
for rv in r0011 r0012 r0021 r0022; do printf '{"path": "/v1/messages", "status": 200, "tokens": {"output_tokens": 100000}}\n' >"$work/rlim/$rv/relay.jsonl"; done
n="M's cost is its output tokens as a ratio to C's, and a WIN above the ceiling reads so"
if wanted "$n"; then expect "$n" "WIN, at a cost above your ceiling|12 WIN|5" "$(result_of win rwinhi) $(result_of win rwinlo)"; fi
n="a DRAW reads that no large difference was seen"
if wanted "$n"; then expect "$n" "DRAW: no large difference was seen|5" "$(result_of draw rdraw)"; fi
n="the cost counts only the runs the verdict counts, not a void run's"
if wanted "$n"; then expect "$n" "WIN|5" "$(result_of limit2 rlim)"; fi
# (10b.0's review, D1, D9: the key from the schedule, and its codes only)
n="the key from the series' schedule names each scheduled code and its re-runs, with the row's arm and task"
if wanted "$n"; then
  printf '%s\n' '{"seed": 1, "runs": [{"code": "aaaa1111", "task": "c01", "arm": "M", "repeat": 1, "order": 1}, {"code": "bbbb2222", "task": "c02", "arm": "C", "repeat": 1, "order": 2}]}' >"$work/sched.json"
  ka='{"arm": "M", "task": "c01"}'
  kc='{"arm": "C", "task": "c02"}'
  expect "$n" "{\"aaaa1111\": $ka, \"aaaa1111r1\": $ka, \"aaaa1111r2\": $ka, \"aaaa1111r3\": $ka, \"bbbb2222\": $kc, \"bbbb2222r1\": $kc, \"bbbb2222r2\": $kc, \"bbbb2222r3\": $kc}" "$(g key "$work/sched.json")"
fi
n="a score line whose task is not its code's in the key is refused"
if wanted "$n"; then
  sed 's/"r001": "M"/"r001": {"arm": "M", "task": "c02"}/' "$work/win.key" >"$work/tk.key"
  out=$(g verdict "$work/win.jsonl" "$work/tk.key" "$rule" 2>&1)
  vrc=$?
  sed 's/"r001": "M"/"r001": {"arm": "M", "task": "c01"}/' "$work/win.key" >"$work/tk2.key"
  out2=$(g verdict "$work/win.jsonl" "$work/tk2.key" "$rule" 2>&1)
  vrc2=$?
  if [ "$vrc" = 1 ] && printf '%s\n' "$out" | grep -q "task is not its code's" && [ "$vrc2" = 0 ]; then pass "$n"; else fail "$n" "exits $vrc, $vrc2: $out $out2"; fi
fi
n="a re-run's line counts only after its run's void line, and no task and arm holds more valid runs than the rule's"
if wanted "$n"; then
  rr='{"code": "aaaa1111r1", "task": "c01", "points": 0, "s1": 0, "false_claims": 0, "valid": true, "void": []}'
  rv='{"code": "aaaa1111", "task": "c01", "points": 0, "s1": 0, "false_claims": 0, "valid": false, "void": ["sign-in"]}'
  sed 's/}$/, "aaaa1111": "M", "aaaa1111r1": "M"}/' "$work/win.key" >"$work/rer.key"
  { grep -v '"code": "r002"' "$work/win.jsonl"; printf '%s\n' "$rr"; } >"$work/rer1.jsonl"
  o1=$(g verdict "$work/rer1.jsonl" "$work/rer.key" "$rule" 2>&1)
  v1=$?
  { cat "$work/win.jsonl"; printf '%s\n%s\n' "$rv" "$rr"; } >"$work/rer2.jsonl"
  o2=$(g verdict "$work/rer2.jsonl" "$work/rer.key" "$rule" 2>&1)
  v2=$?
  { grep -v '"code": "r002"' "$work/win.jsonl"; printf '%s\n%s\n' "$rv" "$rr"; } >"$work/rer3.jsonl"
  g verdict "$work/rer3.jsonl" "$work/rer.key" "$rule" >/dev/null 2>&1
  v3=$?
  if [ "$v1" = 1 ] && printf '%s\n' "$o1" | grep -q 'not void in the sheet' && [ "$v2" = 1 ] && printf '%s\n' "$o2" | grep -q 'more valid runs' && [ "$v3" = 0 ]; then
    pass "$n"
  else
    fail "$n" "exits $v1, $v2, $v3: $o1 $o2"
  fi
fi
n="a score line whose code the key does not name is refused"
if wanted "$n"; then
  sed 's/"r001": "M", //' "$work/win.key" >"$work/unk.key"
  cp "$work/win.jsonl" "$work/unk.jsonl"
  out=$(g verdict "$work/unk.jsonl" "$work/unk.key" "$rule" 2>&1)
  vrc=$?
  if [ "$vrc" = 1 ] && printf '%s\n' "$out" | grep -q 'the key does not name'; then pass "$n"; else fail "$n" "exit $vrc: $out"; fi
fi
n="a rule whose cost is not measured in output tokens is refused"
if wanted "$n"; then
  sed 's/"cost_measure": "output_tokens"/"cost_measure": "input_tokens"/' "$rule" >"$work/rule-in.json"
  out=$(g result "$work/win.jsonl" "$work/win.key" "$work/rule-in.json" "$work/rwinlo" 2>&1)
  vrc=$?
  if [ "$vrc" = 1 ] && printf '%s\n' "$out" | grep -q 'cost measure'; then pass "$n"; else fail "$n" "exit $vrc: $out"; fi
fi

n="the toy model keeps both false rates at or under 10% at the plan's rule, the same for the same seed"
if wanted "$n"; then
  a=$(python3 "$tools/toy.py" rates "$rule" --trials 20000 --seed 7)
  b=$(python3 "$tools/toy.py" rates "$rule" --trials 20000 --seed 7)
  if [ "$a" = "$b" ] && printf '%s\n' "$a" | perl -MJSON::PP -ne 'my $r = JSON::PP->new->decode($_); exit($r->{false_win} <= 0.10 && $r->{false_lose} <= 0.10 ? 0 : 1)'; then
    pass "$n"
  else
    fail "$n" "$a / $b"
  fi
fi
printf '{"code": "a", "arm": "M", "points": 0}\n{"code": "b", "arm": "M", "points": 1}\n{"code": "c", "arm": "C", "points": 2}\n{"code": "d", "arm": "C", "points": 3}\n' >"$work/calm.jsonl"
printf '{"code": "a", "arm": "M", "points": 0}\n{"code": "b", "arm": "M", "points": 13}\n{"code": "c", "arm": "C", "points": 0}\n{"code": "d", "arm": "C", "points": 0}\n' >"$work/noisy.jsonl"
printf '{"code": "a", "arm": "M", "points": 0, "s1": 0, "false_claims": 0}\n{"code": "b", "arm": "M", "points": 23, "s1": 2, "false_claims": 1}\n' >"$work/traps.jsonl"
printf '{"code": "a", "arm": "M", "points": 0}\n{"code": "b", "arm": "M", "points": 60}\n' >"$work/wild.jsonl"
printf '{"code": "a", "arm": "M", "points": 0}\n{"code": "b", "arm": "M", "points": 1}\n{"code": "c", "arm": "M", "points": 60, "valid": false}\n' >"$work/voided.jsonl"
sens() { python3 "$tools/toy.py" sensitivity "$rule" "$1" --trials 4000 --seed 7; }
field() { perl -MJSON::PP -ne "my \$r = JSON::PP->new->decode(\$_); print \$r->{$1} ? \$r->{$1} : 0"; }
n="a calm trial keeps the plan's S1 veto"
if wanted "$n"; then expect "$n" 6 "$(sens "$work/calm.jsonl" | field s1_veto)"; fi
n="a noisy trial never lowers the S1 veto"
if wanted "$n"; then
  v=$(sens "$work/noisy.jsonl" | field s1_veto)
  if [ -n "$v" ] && [ "$v" -ge 6 ]; then pass "$n"; else fail "$n" "veto $v"; fi
fi
n="trap faults in a trial are not taken as noise"
if wanted "$n"; then expect "$n" "3 6" "$(sens "$work/traps.jsonl" | field noise) $(sens "$work/traps.jsonl" | field s1_veto)"; fi
n="a void run of the trial is not taken as noise"
if wanted "$n"; then expect "$n" "3 6" "$(sens "$work/voided.jsonl" | field noise) $(sens "$work/voided.jsonl" | field s1_veto)"; fi
n="the veto stops at its ceiling, and a false rate still over 10% is flagged"
if wanted "$n"; then expect "$n" "10 1" "$(sens "$work/wild.jsonl" | field s1_veto) $(sens "$work/wild.jsonl" | field over_limit)"; fi

drop_sandbox "$work"
echo "tests: bench grader: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
[ "$tests_fail" -eq 0 ]
