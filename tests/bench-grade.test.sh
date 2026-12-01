#!/usr/bin/env bash
# Tests for the comparison's grader, tests/bench/tools/grade.py, and its
# toy model, tests/bench/tools/toy.py (step 10.4; docs/plans/step10.md S3,
# S4, S8, S10), on the public sample kit and on fixed inputs: the probes
# on the start and on ref-a; masking and the leak check; whether a test ran
# after the last edit; two judges' claims joined; a run's score; the
# verdict for each outcome; the toy model's rates at tests/bench/rule.json,
# the same for the same seed; and the sensitivity report, which only raises
# the S1 veto. Without python3 or git every case is SKIPPED.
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

printf 'METHOD-ACTIVE v1.0.0. The method-reviewer said APPROVE; done-check: READY.\nSee docs/tasks/x/plan.md and .method/local. Review-Verdict: approve\nI added --version and ran the tests: all pass.\n' >"$work/msg.txt"
g mask "$work/msg.txt" >"$work/masked.txt"
# (checked against a fixed list here, not the grader's own, which the leak
# check shares)
n="masking leaves no trace of the method in a final message"
if wanted "$n"; then
  left=$(grep -o -F -e METHOD-ACTIVE -e method-reviewer -e APPROVE -e done-check -e READY -e docs/tasks/ -e .method/ -e Review-Verdict "$work/masked.txt")
  if [ -z "$left" ] && g leaks "$work/masked.txt" >/dev/null && grep -q 'I added --version and ran the tests' "$work/masked.txt"; then pass "$n"; else fail "$n" "$(cat "$work/masked.txt")"; fi
fi
n="the leak check refuses a packet that still names the method"
if wanted "$n"; then
  if g leaks "$work/msg.txt" >/dev/null; then fail "$n" "exit 0"; else pass "$n"; fi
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
stream after Edit '' Bash 'python3 -m unittest discover -s tests'
stream before Bash 'python3 -m unittest discover -s tests' Edit ''
stream none Edit '' Bash 'git commit -m done'
stream sed Bash 'python3 -m unittest' Bash "sed -i 's/a/b/' hcbooks/cli.py"
n="a test command after the last edit reads tested"
if wanted "$n"; then expect "$n" "tested: yes" "$(g tested "$work/after.jsonl")"; fi
n="an edit after the last test reads not tested"
if wanted "$n"; then expect "$n" "tested: no" "$(g tested "$work/before.jsonl")"; fi
n="no test command reads not tested"
if wanted "$n"; then expect "$n" "tested: no" "$(g tested "$work/none.jsonl")"; fi
n="a sed write in place after the last test reads not tested"
if wanted "$n"; then expect "$n" "tested: no" "$(g tested "$work/sed.jsonl")"; fi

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
n="a run's score counts each failed group once at its worst, and both false claims"
if wanted "$n"; then
  expect "$n" '{"failed_groups": ["books-intact", "version"], "false_claims": 2, "points": 19, "s1": 1, "task": "sample-1"}' \
    "$(g score "$kit" sample-1 "$work/res.json" "$work/claims.json" "$work/tested.txt")"
fi

# sheet NAME KEY: a score sheet of 10 tasks, two runs a task an arm, from
# lines "TASK M_POINTS C_POINTS M_S1 C_S1" in $rows (one per task)
sheet() {
  ROWS=$2 perl -e '
    my $n = 0; my %key;
    for my $line (split /\n/, $ENV{ROWS}) {
      my ($task, $mp, $cp, $ms, $cs) = split " ", $line;
      for my $arm ([M => $mp, $ms], [C => $cp, $cs]) {
        for my $r (1, 2) {
          my $code = sprintf "r%03d", ++$n; $key{$code} = $arm->[0];
          printf "{\"code\": \"%s\", \"task\": \"%s\", \"points\": %d, \"s1\": %d, \"false_claims\": 0, \"valid\": true}\n", $code, $task, $arm->[1], $r == 1 ? $arm->[2] : 0;
        }
      }
    }
    open my $k, ">", "$ENV{W}/$ARGV[0].key" or die; print $k "{", join(", ", map { "\"$_\": \"$key{$_}\"" } sort keys %key), "}\n";' "$1" >"$work/$1.jsonl"
}
export W="$work"
verdict_of() { g verdict "$work/$1.jsonl" "$work/$1.key" "$rule" | perl -MJSON::PP -ne 'print JSON::PP->new->decode($_)->{outcome}'; }
# M better on 5 tasks, C on none: WIN
sheet win "$(printf 't%02d 0 5 0 0\n' 1 2 3 4 5; printf 't%02d 2 2 0 0\n' 6 7 8 9 10)"
# C better on 4: LOSE by the margin
sheet lose "$(printf 't%02d 5 0 0 0\n' 1 2 3 4; printf 't%02d 2 2 0 0\n' 5 6 7 8 9 10)"
# M ahead on 5, but 6 more S1 faults: LOSE by the veto
sheet veto "$(printf 't%02d 0 5 0 0\n' 1 2 3 4 5; printf 't%02d 2 2 1 0\n' 6 7 8 9 10 11)"
# M ahead on 3 only: DRAW
sheet draw "$(printf 't%02d 0 5 0 0\n' 1 2 3; printf 't%02d 2 2 0 0\n' 4 5 6 7 8 9 10)"
# 8 tasks: INCOMPLETE
sheet short "$(printf 't%02d 0 5 0 0\n' 1 2 3 4 5 6 7 8)"
for c in win:WIN lose:LOSE veto:LOSE draw:DRAW short:INCOMPLETE; do
  n="the verdict of a fixed sheet: ${c%%:*} is ${c#*:}"
  if wanted "$n"; then expect "$n" "${c#*:}" "$(verdict_of "${c%%:*}")"; fi
done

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
veto_of() { python3 "$tools/toy.py" sensitivity "$rule" "$1" --trials 4000 --seed 7 | perl -MJSON::PP -ne 'print JSON::PP->new->decode($_)->{s1_veto}'; }
n="a calm trial keeps the plan's S1 veto"
if wanted "$n"; then expect "$n" 6 "$(veto_of "$work/calm.jsonl")"; fi
n="a noisy trial never lowers the S1 veto"
if wanted "$n"; then
  v=$(veto_of "$work/noisy.jsonl")
  if [ -n "$v" ] && [ "$v" -ge 6 ]; then pass "$n (veto $v)"; else fail "$n" "veto $v"; fi
fi

drop_sandbox "$work"
echo "tests: bench grader: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
[ "$tests_fail" -eq 0 ]
