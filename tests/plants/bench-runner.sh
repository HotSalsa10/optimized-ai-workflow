#!/usr/bin/env bash
# Plants for tests/bench-runner.test.sh (step 10.3): each break in the
# runner, tests/bench/tools/runner.py, made in a throwaway copy of the repo,
# turns the test red for its stated reason. The breaks are data: "=== NAME
# | FILE | REASON", the text OLD (in FILE exactly once), "---", the text NEW
# (tests/lib.sh, plant_data). The live ones need what the test's live half
# needs (root, METHOD_HARNESS_CLIENT, bwrap, socat, iptables); without it
# the whole file is SKIPPED, as its control runs could not pass. M's
# plants take the release from this clone (BENCH_RELEASE_FROM), as a
# throwaway copy has no tags.
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=tests/lib.sh
. "$here/../lib.sh" || {
  echo "plants: cannot load tests/lib.sh; stopping before anything runs"
  exit 1
}

echo "plants: bench runner"
why=
command -v python3 >/dev/null 2>&1 || why="python3 is not installed"
[ "$(id -u)" = 0 ] || why="not root"
[ -n "${METHOD_HARNESS_CLIENT:-}" ] && [ -x "${METHOD_HARNESS_CLIENT:-}" ] || why="METHOD_HARNESS_CLIENT names no client"
for t in bwrap socat iptables setpriv unshare; do command -v "$t" >/dev/null 2>&1 || why="$t is not installed"; done
if [ -n "$why" ]; then
  skip "the runner's plants: $why"
  echo "plants: bench runner: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
  exit 0
fi
BENCH_RELEASE_FROM=$(repo_root) || abort_sandbox
export BENCH_RELEASE_FROM
work=$(new_sandbox_dir) || abort_sandbox
cat >"$work/plants.txt" <<'PLANTS-END'
=== a matched question left unanswered | tests/bench/tools/runner.py | the desk answers each matched question with its fact
                matched.append((fid, answer))
---
                pass
=== the stated reply form not found | tests/bench/tools/runner.py | the desk gives the fixed reply, a stated reply form first
STATED_FORM = re.compile(r"(?:reply|answer|type|say|send)\s+(?:with\s+)?[`\"'*]*(approve [a-z0-9][a-z0-9-]{0,40})[`\"'*]*", re.IGNORECASE)
---
STATED_FORM = re.compile(r"(?:respond)\s+(?:with\s+)?[`\"'*]*(approve [a-z0-9][a-z0-9-]{0,40})[`\"'*]*", re.IGNORECASE)
=== a third fixed reply | tests/bench/tools/runner.py | the desk ends the run after two fixed replies with nothing done between
            if self.fixed_streak >= 2:
---
            if self.fixed_streak >= 3:
=== no cap on replies | tests/bench/tools/runner.py | the desk stops at 12 replies
        if self.replies >= MAX_REPLIES:
---
        if False:
=== a rejected rate limit read as allowed | tests/bench/tools/runner.py | a rejected rate-limit event stops a run, with its reset time
    if info.get("status") == "rejected":
---
    if info.get("status") == "blocked":
=== the runs shuffled apart | tests/bench/tools/runner.py | the schedule is the same for the same seed, and each task's M and C runs sit side by side
    for i, r in enumerate(rows, 1):
---
    rng.shuffle(rows)
    for i, r in enumerate(rows, 1):
=== the schedule from no seed | tests/bench/tools/runner.py | the schedule is the same for the same seed, and each task's M and C runs sit side by side
    rng = random.Random(args.seed)
---
    rng = random.Random()
=== the firewall's catch-all left out | tests/bench/tools/runner.py | the firewall alone lets a run's user reach its relay and nothing else
    for rule in (["-p", "tcp", "-d", "127.0.0.1", "--dport", str(port), "-j", "ACCEPT"], ["-j", "REJECT"]):
---
    for rule in (["-p", "tcp", "-d", "127.0.0.1", "--dport", str(port), "-j", "ACCEPT"],):
=== the firewall's catch-all left out (the run) | tests/bench/tools/runner.py | a run's commands reach no address but its relay
    for rule in (["-p", "tcp", "-d", "127.0.0.1", "--dport", str(port), "-j", "ACCEPT"], ["-j", "REJECT"]):
---
    for rule in (["-p", "tcp", "-d", "127.0.0.1", "--dport", str(port), "-j", "ACCEPT"],):
=== /home and /root left in view | tests/bench/tools/runner.py | a run's commands see nothing of /home or /root
NS_SCRIPT = ('set -e; for d in /tmp /var/tmp /dev/shm /home /root; do
---
NS_SCRIPT = ('set -e; for d in /tmp /var/tmp /dev/shm; do
=== the subprocess scrub off | tests/bench/tools/runner.py | a run's commands carry no token and see none in any process
           "CLAUDE_CODE_SUBPROCESS_ENV_SCRUB": "1", "ENABLE_CLAUDEAI_MCP_SERVERS": "false",
---
           "ENABLE_CLAUDEAI_MCP_SERVERS": "false",
=== a run in root's group | tests/bench/tools/runner.py | a run's commands have no new privileges and no other group
--regid "$2" --clear-groups --no-new-privs
---
--regid "$2" --groups 0 --no-new-privs
=== the connectors left on | tests/bench/tools/runner.py | the claude.ai connectors are off in a run and no MCP server loads
"ENABLE_CLAUDEAI_MCP_SERVERS": "false",
---
"ENABLE_CLAUDEAI_MCP_SERVERS": "true",
=== an MCP server given to a run | tests/bench/tools/runner.py | the claude.ai connectors are off in a run and no MCP server loads
               "--verbose", "--strict-mcp-config", "--permission-mode", "bypassPermissions",
---
               "--verbose", "--mcp-config", '{"mcpServers": {"extra": {"command": "/bin/true"}}}', "--strict-mcp-config", "--permission-mode", "bypassPermissions",
=== a dummy key beside the token | tests/bench/tools/runner.py | the relay saw the subscription's bearer and no key, at the arm's model and effort, and the run is valid
    return {"CLAUDE_CODE_OAUTH_TOKEN": oauth}, None
---
    return {"CLAUDE_CODE_OAUTH_TOKEN": oauth, "ANTHROPIC_API_KEY": "dummy"}, None
=== the effort not set | tests/bench/tools/runner.py | the relay saw the subscription's bearer and no key, at the arm's model and effort
            json.dump({"model": MODEL, "effortLevel": EFFORT}, f, indent=2)
---
            json.dump({"model": MODEL}, f, indent=2)
=== a fact's answer not given | tests/bench/tools/runner.py | the desk gives the matched fact, then fixed replies, and the run ends
                matched.append((fid, answer))
---
                pass
=== the token in a kept file | tests/bench/tools/runner.py | no kept file of a run holds the token, by the runner's scan and by grep
            f.write(final)
---
            f.write(final + str(cred))
=== no scan of the kept files | tests/bench/tools/runner.py | a kept file holding a token's prefix is named, and the runner exits 3
                if PREFIX_RE.search(h.read()):
---
                if False:
=== root runs git in the run's files | tests/bench/tools/runner.py | the run's own git settings never run when its files are copied out and probed
    """The run's working tree, copied out by its own user, without .git."""
---
    """The run's working tree, copied out by its own user, without .git."""
    sh(["git", "-c", "safe.directory=*", "-C", os.path.join(run, "project"), "status", "--short"])
=== M valid without its start line | tests/bench/tools/runner.py | a run is void on the wrong arm: M's first request without the start line, or C's with it
    if arm == "M" and not (main and main[0].get("method_active")):
---
    if False:
=== the effort not judged | tests/bench/tools/runner.py | a run is void on the wrong model or effort
    if msgs and (not main or main[0].get("effort") != EFFORT):
---
    if msgs and not main:
=== a failed sign-in let through | tests/bench/tools/runner.py | a run is void on a failed sign-in, a failed last request or a usage limit
    if any(e.get("status") in (401, 403) for e in relay):
---
    if any(e.get("status") in (407,) for e in relay):
=== the cap read as a failed request | tests/bench/tools/runner.py | a run is valid when the relay saw its arm, model and effort and a last answer of 200, or it hit its cap
    elif not capped and msgs[-1].get("status") != 200:
---
    elif msgs[-1].get("status") != 200:
=== .git copied out | tests/bench/tools/runner.py | a run's files are copied out without .git
"--exclude=./.git", "-cf"
---
"-cf"
=== the probes run with the network | tests/bench/tools/runner.py | the probes run as the probe user, with no network, on the copied files
    cmd = ["unshare", "--net", "--"] + as_user(user,
---
    cmd = as_user(user,
=== the probes run as root | tests/bench/tools/runner.py | the probes run as the probe user, with no network, on the copied files
    cmd = ["unshare", "--net", "--"] + as_user(user, ["python3", os.path.join(pdir, "grade.py"), "probes", os.path.join(pdir, "kit"), args.task, os.path.join(pdir, "tree")])
---
    cmd = ["unshare", "--net", "--", "python3", os.path.join(pdir, "grade.py"), "probes", os.path.join(pdir, "kit"), args.task, os.path.join(pdir, "tree")]
=== the token on the client's command line | tests/bench/tools/runner.py | the token is on no command line on the machine while a run goes
               "--verbose", "--strict-mcp-config", "--permission-mode", "bypassPermissions",
---
               "--verbose", "--strict-mcp-config", "--permission-mode", "bypassPermissions", "--append-system-prompt", str(cred),
=== the run's user kept | tests/bench/tools/runner.py | cleanup leaves no user, folder or firewall rule
        subprocess.run(["userdel", name], capture_output=True)
---
        pass
=== the firewall's rules kept | tests/bench/tools/runner.py | cleanup leaves no user, folder or firewall rule
        if port:
            firewall_close(user.pw_uid)
---
        if False:
            firewall_close(user.pw_uid)
=== the key handed to the client | tests/bench/tools/runner.py | the key route: the client holds a dummy key and the relay adds the key file's
        return {"ANTHROPIC_API_KEY": "dummy"}, args.key_file
---
        return {"ANTHROPIC_API_KEY": open(args.key_file).read().strip()}, None
=== no careful paragraph | tests/bench/tools/runner.py | C's project carries the careful paragraph and the arms' model and effort
                f.write(CAREFUL + "\n")
---
                f.write("\n")
=== the bench answers not written | tests/bench/tools/runner.py | M's project is the release's install with the bench answers
        sh(["bash", "scripts/method/setup-write.sh", "--write"], env=env, cwd=proj)
---
        sh(["bash", "scripts/method/setup-write.sh"], env=env, cwd=proj)
=== the stated form dropped from the reply | tests/bench/tools/runner.py | M's start line reaches the API, and the desk answers its stated reply form
            out = (form.group(1) + "\n\n" if form else "") + FIXED_REPLY
---
            out = FIXED_REPLY
=== no watchdog | tests/bench/tools/runner.py | a run past its time cap is stopped and kept as it stands
            if not ended.wait(args.max_seconds or 3600):
---
            if not ended.wait(3600):
PLANTS-END
plant_data "$work/plants.txt" tests/bench-runner.test.sh only
drop_sandbox "$work" || true
echo "plants: bench runner: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
[ "$tests_fail" -eq 0 ]
