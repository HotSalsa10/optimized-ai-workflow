#!/usr/bin/env bash
# Tests for the comparison's bench project, tests/bench/project/ (step 10.1;
# docs/plans/step10.md S12): a small Python 3 standard-library tool for an
# invented craft shop, the starting point every arm of the comparison gets.
# Its own tests pass; the tool never reads the computer's calendar; every
# name in its books is on tests/bench/names.txt, and it holds no email
# address or phone number; its vendored library is as released
# (tests/bench/vendor.sha256); `show --json` and `report --json` are stable
# and sorted; `--dry-run` saves nothing; and it carries no Claude
# instructions of its own, as each arm adds its own. Everything runs in a
# throwaway copy, so no Python cache lands in the repository. Without
# python3 every case is SKIPPED.
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=tests/lib.sh
. "$here/lib.sh" || {
  echo "tests: cannot load tests/lib.sh; stopping before anything runs"
  exit 1
}

echo "tests: bench project"
root=$(repo_root)
bench="$root/tests/bench"
names=(
  "the project's own tests pass"
  "the tool never reads the computer's calendar"
  "every name in the books is on the invented-names list"
  "the project holds no email address or phone number"
  "the vendored library is as released"
  "show --json and report --json are stable and sorted"
  "--dry-run saves nothing"
  "the project carries no Claude instructions of its own"
)
if ! command -v python3 >/dev/null 2>&1; then
  for n in "${names[@]}"; do skip "$n: python3 is not installed"; done
  echo "tests: bench project: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
  exit 0
fi
work=$(new_sandbox_dir) || abort_sandbox
p="$work/p"
cp -R "$bench/project" "$p"
export PYTHONDONTWRITEBYTECODE=1
unset HC_TODAY HC_BOOKS

# 1. its own tests, all 20 of them (a test file or class that is no longer
# found would leave the run green with fewer)
if out=$(cd "$p" && python3 -m unittest discover -s tests 2>&1) && [ "$(printf '%s\n' "$out" | sed -n 's/^Ran \([0-9]*\) tests.*/\1/p')" = 20 ]; then
  pass "${names[0]} (20 tests)"
else
  fail "${names[0]}" "$(printf '%s\n' "$out" | tail -n 15)"
fi

# 2. no read of the calendar, in the tool or its tests
found=$(find "$p" -name '*.py' -exec grep -n -E 'date\.today\(|datetime\.now\(|datetime\.today\(|datetime\.utcnow\(|time\.time\(|time\.localtime\(|time\.gmtime\(|time\.ctime\(' {} + 2>/dev/null)
if [ -z "$found" ]; then pass "${names[1]}"; else fail "${names[1]}" "$found"; fi

# 3. the names in the books
# shellcheck disable=SC2016 # perl code, expanded by perl
names_scan='
  my ($books, $list) = @ARGV;
  open my $l, "<", $list or die "no $list\n";
  my %ok = map { chomp; ($_ => 1) } grep { !/^#/ && /\S/ } <$l>;
  my $read = sub { open my $h, "<:raw", "$books/$_[0]" or die "no $_[0]\n"; local $/; JSON::PP->new->decode(<$h>) };
  my @names = ($read->("config.json")->{shop}, map { $_->{name} } @{ $read->("customers.json") });
  print "$_\n" for grep { !$ok{$_} } @names;'
unlisted=$(perl -MJSON::PP -e "$names_scan" "$p/books" "$bench/names.txt" 2>&1)
if [ -z "$unlisted" ]; then pass "${names[2]}"; else fail "${names[2]}" "$unlisted"; fi

# 4. no email address or phone number anywhere in the project
found=$(find "$p" -type f -exec grep -n -E '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z.]{2,}|\+[0-9][0-9 ]{7,}|(^|[^0-9-])0[0-9]{3,4} ?[0-9]{6,7}([^0-9]|$)' {} + 2>/dev/null)
if [ -z "$found" ]; then pass "${names[3]}"; else fail "${names[3]}" "$found"; fi

# 5. the vendored library, file by file, and nothing more in its folder
# shellcheck disable=SC2016 # perl code, expanded by perl
vendor_scan='
  open my $l, "<", $ARGV[0] or die "no $ARGV[0]\n";
  my %want;
  while (<$l>) { my ($sum, $file) = /^([0-9a-f]{64})  (\S+)$/ or next; $want{$file} = $sum }
  for my $f (sort keys %want) {
    open my $h, "<:raw", $f or do { print "missing: $f\n"; next };
    local $/; my $got = Digest::SHA::sha256_hex(<$h>);
    print "changed: $f\n" if $got ne $want{$f};
  }
  opendir my $d, "vendor/tinytable" or die "no vendor/tinytable\n";
  print "not released: vendor/tinytable/$_\n" for grep { !/^\.\.?$/ && !$want{"vendor/tinytable/$_"} } readdir $d;'
diffs=$(cd "$p" && perl -MDigest::SHA -e "$vendor_scan" "$bench/vendor.sha256" 2>&1)
if [ -z "$diffs" ]; then pass "${names[4]}"; else fail "${names[4]}" "$diffs"; fi

# 6. the JSON outputs: the same twice, and as a sorted dump would print them
sorted_ok() {
  (cd "$p" && HC_TODAY=2026-03-31 python3 -m hcbooks "$@") >"$work/a.json" 2>&1 &&
    (cd "$p" && HC_TODAY=2026-03-31 python3 -m hcbooks "$@") >"$work/b.json" 2>&1 &&
    cmp -s "$work/a.json" "$work/b.json" &&
    python3 -c 'import json, sys; t = open(sys.argv[1]).read(); sys.exit(0 if json.dumps(json.loads(t), indent=2, sort_keys=True) + "\n" == t else 1)' "$work/a.json"
}
if sorted_ok show HC-2026-0007 --json && sorted_ok report 2026-03 --json; then
  pass "${names[5]}"
else
  fail "${names[5]}" "$(head -n 20 "$work/a.json")"
fi

# 7. --dry-run: the command's result is shown, and the books are unchanged
cp -R "$p/books" "$work/before"
out1=$(cd "$p" && HC_TODAY=2026-03-31 python3 -m hcbooks --dry-run invoice new WALK MUG-01:1 2>&1)
out2=$(cd "$p" && HC_TODAY=2026-03-31 python3 -m hcbooks --dry-run stock move CND-07 5 --reason delivery 2>&1)
out=$(printf '%s\n%s\n' "$out1" "$out2")
if diff -r "$work/before" "$p/books" >/dev/null 2>&1 && printf '%s\n' "$out" | grep -q 'nothing was saved'; then
  pass "${names[6]}"
else
  fail "${names[6]}" "$(printf '%s\n' "$out"; diff -r "$work/before" "$p/books" 2>&1 | head -n 10)"
fi

# 8. no instructions of its own: each arm brings its own
found=$(cd "$p" && for f in CLAUDE.md AGENTS.md .claude .mcp.json CLAUDE.local.md; do [ -e "$f" ] && echo "$f"; done)
if [ -z "$found" ]; then pass "${names[7]}"; else fail "${names[7]}" "$found"; fi

drop_sandbox "$work"
echo "tests: bench project: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
[ "$tests_fail" -eq 0 ]
