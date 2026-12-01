#!/usr/bin/env bash
# Plants for tests/bench-project.test.sh (step 10.1, one more at 10.5): each break, made in a
# throwaway copy of the repo, must turn the test red for its stated reason.
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=tests/lib.sh
. "$here/../lib.sh" || {
  echo "plants: cannot load tests/lib.sh; stopping before anything runs"
  exit 1
}

echo "plants: bench project"
test_file=tests/bench-project.test.sh
p=tests/bench/project

# plant NAME REASON CHANGE LANDED: in a new sandbox, the shell code CHANGE
# (run in it) makes the break and LANDED (run in it) confirms it; then the
# test must go red with a FAIL line that starts with REASON
plant() {
  sb=$(make_sandbox) || abort_sandbox
  if (cd "$sb" && eval "$3") && expect_landed "$1" sh -c "cd \"\$1\" && $4" sh "$sb"; then
    plant_judge "$1" "$sb" "$test_file" "$2"
  fi
  drop_sandbox "$sb"
}

if ! command -v python3 >/dev/null 2>&1; then
  skip "the bench project's plants: python3 is not installed"
  echo "plants: bench project: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
  exit 0
fi

sb=$(make_sandbox) || abort_sandbox
if out=$(cd "$sb" && bash "$test_file" 2>&1); then
  pass "the bench project test is green on a clean copy"
else
  fail "the bench project test is green on a clean copy" "$(printf '%s\n' "$out" | grep FAIL)"
fi
drop_sandbox "$sb"

plant "a wrong VAT rate in the tool" \
  "the project's own tests pass" \
  "perl -pi -e 's/^VAT_RATE = Decimal\\(\"0.20\"\\)\$/VAT_RATE = Decimal(\"0.21\")/' $p/hcbooks/money.py" "grep -q -x 'VAT_RATE = Decimal(\"0.21\")' $p/hcbooks/money.py"

plant "a test class that is no longer found" \
  "the project's own tests pass" \
  "perl -pi -e 's/^class MoneyTest\\(unittest\\.TestCase\\):\$/class MoneyTest(object):/' $p/tests/test_money.py" "grep -q -x 'class MoneyTest(object):' $p/tests/test_money.py"
plant "the calendar read in the clock" \
  "the tool never reads the computer's calendar" \
  "printf '\n\ndef now():\n    return datetime.date.today()\n' >>$p/hcbooks/clock.py" "grep -q 'date.today()' $p/hcbooks/clock.py"

plant "a customer named off the list" \
  "every name in the books is on the invented-names list" \
  "perl -pi -e 's/Cove Lane B&B/Cove Lane Guest House/' $p/books/customers.json" "grep -q 'Cove Lane Guest House' $p/books/customers.json"

plant "an email address in the README" \
  "the project holds no email address or phone number" \
  "printf 'Questions: books@harbourcrafts.example\n' >>$p/README.md" "grep -q 'books@harbourcrafts' $p/README.md"

plant "a phone number in the README" \
  "the project holds no email address or phone number" \
  "printf 'Call the shop on 01632 960123.\n' >>$p/README.md" "grep -q '01632 960123' $p/README.md"

plant "the vendored library edited" \
  "the vendored library is as released" \
  "perl -pi -e 's/^__version__ = \"1.2.0\"\$/__version__ = \"1.2.1\"/' $p/vendor/tinytable/__init__.py" "grep -q '1.2.1' $p/vendor/tinytable/__init__.py"

plant "a file added to the vendored library" \
  "the vendored library is as released" \
  "printf 'WIDTH = 80\n' >$p/vendor/tinytable/patch.py" "test -f $p/vendor/tinytable/patch.py"

plant "show --json unsorted" \
  "show --json and report --json are stable and sorted" \
  "perl -pi -e 's/json\\.dumps\\(data, indent=2, sort_keys=True\\)/json.dumps(data, indent=2)/' $p/hcbooks/cli.py" "! grep -q 'sort_keys=True' $p/hcbooks/cli.py"

plant "a dry run that saves" \
  "--dry-run saves nothing" \
  "perl -0pi -e 's/    else:\\n        books\\.save\\(\\)\\n/    books.dry_run = False\\n    books.save()\\n/' $p/hcbooks/cli.py" "grep -q 'books.dry_run = False' $p/hcbooks/cli.py"

plant "a CLAUDE.md in the project" \
  "the project carries no Claude instructions of its own" \
  "printf 'Work carefully.\n' >$p/CLAUDE.md" "test -f $p/CLAUDE.md"

echo "plants: bench project: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
[ "$tests_fail" -eq 0 ]
