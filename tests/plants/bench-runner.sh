#!/usr/bin/env bash
# Plants for tests/bench-runner.test.sh (step 10.3, more at 10.5): each break
# in the runner, tests/bench/tools/runner.py, or in the relay's part in a
# run, made in a throwaway copy of the repo, turns the test red for its
# stated reason, with only that reason's cases kept. The breaks are data:
# "=== NAME | FILE | REASON", the text OLD (in FILE exactly once), "---", the
# text NEW (tests/lib.sh, plant_data). Those of the import half run wherever
# python3 with its pwd module runs (CI too); the live ones need what the
# test's live half needs (root, METHOD_HARNESS_CLIENT, bwrap, socat,
# iptables, ip6tables, setpriv, unshare, pkill, pgrep) and are SKIPPED
# without it, as their control runs could not pass. M's plants take the
# release from this clone (BENCH_RELEASE_FROM), as a throwaway copy has no
# tags.
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=tests/lib.sh
. "$here/../lib.sh" || {
  echo "plants: cannot load tests/lib.sh; stopping before anything runs"
  exit 1
}

echo "plants: bench runner"
if ! command -v python3 >/dev/null 2>&1 || ! python3 -c 'import pwd' >/dev/null 2>&1; then
  skip "the runner's plants: python3 with its pwd module is not here"
  echo "plants: bench runner: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
  exit 0
fi
why=
[ "$(id -u)" = 0 ] || why="not root"
[ -n "${METHOD_HARNESS_CLIENT:-}" ] && [ -x "${METHOD_HARNESS_CLIENT:-}" ] || why="METHOD_HARNESS_CLIENT names no client"
for t in bwrap socat iptables ip6tables setpriv unshare pkill pgrep; do command -v "$t" >/dev/null 2>&1 || why="$t is not installed"; done
BENCH_RELEASE_FROM=$(repo_root) || abort_sandbox
export BENCH_RELEASE_FROM
work=$(new_sandbox_dir) || abort_sandbox
cat >"$work/units.txt" <<'PLANTS-END'
=== a matched question left unanswered | tests/bench/tools/runner.py | the desk answers each fact a question asks for
               if fid not in self.given and any(t.search(asked) for t in triggers)]
---
               if False]
=== a fact given for a statement | tests/bench/tools/runner.py | the desk gives no fact for a statement that asks nothing
        asked = "\n".join(unquote(line, self.grams) for line in text.splitlines() if "?" in line)
---
        asked = "\n".join(unquote(line, self.grams) for line in text.splitlines())
=== a fact given again | tests/bench/tools/runner.py | the desk gives each fact once, then the stated reply form
               if fid not in self.given and any(t.search(asked) for t in triggers)]
---
               if any(t.search(asked) for t in triggers)]
=== the stated reply form not found | tests/bench/tools/runner.py | the desk gives the fixed reply, a stated reply form first
STATED_FORM = re.compile(r"\b(?:reply|answer|type|say|send|respond)\b
---
STATED_FORM = re.compile(r"\b(?:respondx)\b
=== a reply form after a colon not read | tests/bench/tools/runner.py | the desk reads a reply form after a colon, and several approvals in one
STATED_FORM = re.compile(r"\b(?:reply|answer|type|say|send|respond)\b[^\n`\"'*]{0,20}?[`\"'*]*"
---
STATED_FORM = re.compile(r"\b(?:reply|answer|type|say|send|respond)\b\s*[`\"'*]*"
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
=== no figure taken out of an event | tests/bench/tools/runner.py | the kept stream keeps no usage-limit figure and no cost
    return drop_figures(event)
---
    return event
=== a rate-limit event kept whole | tests/bench/tools/runner.py | the kept stream keeps no usage-limit figure and no cost
        return {"type": "rate_limit_event", "rate_limit_info": {k: info[k] for k in ("status", "resetsAt") if k in info}}
---
        return {"type": "rate_limit_event", "rate_limit_info": dict(info)}
=== M valid without its start line | tests/bench/tools/runner.py | a run is void on the wrong arm: M's first request without the release's start line, or C's with one
    if arm == "M" and not (msgs and msgs[0].get("method_version") == RELEASE):
---
    if False:
=== the start line's release not read | tests/bench/tools/runner.py | a run is void on the wrong arm: M's first request without the release's start line, or C's with one
    if arm == "M" and not (msgs and msgs[0].get("method_version") == RELEASE):
---
    if arm == "M" and not (msgs and msgs[0].get("method_active")):
=== only the first request's model and no effort judged | tests/bench/tools/runner.py | a run is void when any request is at another model or effort
    if any(e.get("model") != MODEL or e.get("effort") != EFFORT for e in msgs if e.get("status") != "over-cap"):
---
    if any(e.get("model") != MODEL for e in msgs[:1]):
=== a failed sign-in let through | tests/bench/tools/runner.py | a run is void on a failed sign-in, a failed last request, a usage limit, an MCP server, a server tool asked for, or the runner's failure
    if any(e.get("status") in (401, 403) for e in relay):
---
    if any(e.get("status") in (407,) for e in relay):
=== an MCP server not voiding a run | tests/bench/tools/runner.py | a run is void on a failed sign-in, a failed last request, a usage limit, an MCP server, a server tool asked for, or the runner's failure
    if mcp_servers:
        why.append("an MCP server")
---
    if False:
        why.append("an MCP server")
=== a server tool asked for not voiding a run | tests/bench/tools/runner.py | a run is void on a failed sign-in, a failed last request, a usage limit, an MCP server, a server tool asked for, or the runner's failure
    if any(e.get("refused") == SERVER_TOOL for e in relay):
---
    if False:
=== the runner's failure not voiding a run | tests/bench/tools/runner.py | a run is void on a failed sign-in, a failed last request, a usage limit, an MCP server, a server tool asked for, or the runner's failure
    if status == "failed":
        why.append("the runner failed")
---
    if False:
        why.append("the runner failed")
=== the cap read as a failed request | tests/bench/tools/runner.py | a run is valid when every request is at the arms' model and effort and its start line is the arm's, or it hit its cap
    elif not capped and msgs[-1].get("status") != 200:
---
    elif msgs[-1].get("status") != 200:
=== the run's last words taken for its report | tests/bench/tools/runner.py | the report the judges read is the run's own text after its last edit of the project, to the end
    def report(self):
        for kind in ("edit", "tool"):
---
    def report(self):
        return "\n".join(t for k, t in self.items[-1:] if k == "text")
        for kind in ("edit", "tool"):
=== a subagent's text read as the run's | tests/bench/tools/runner.py | the report the judges read is the run's own text after its last edit of the project, to the end
        if event.get("parent_tool_use_id"):
            return
---
        if False:
            return
=== the arms' settings not checked | tests/bench/tools/runner.py | the runner names each arm setting a project's settings lack
    missing = [k for k, v in ARM_SETTINGS.items() if k != "env" and have.get(k) != v]
---
    missing = []
=== the runner's environment handed to the relay | tests/bench/tools/runner.py | the relay's environment carries the session's proxy settings and a CA copy its user can read, and nothing else
    env = {"PATH": "/usr/bin:/bin", "PYTHONDONTWRITEBYTECODE": "1"}
    for k in ("HTTPS_PROXY", "https_proxy", "NO_PROXY", "no_proxy"):
---
    env = dict(os.environ)
    for k in ("HTTPS_PROXY", "https_proxy", "NO_PROXY", "no_proxy"):
=== the proxy not handed to the relay | tests/bench/tools/runner.py | the relay's environment carries the session's proxy settings and a CA copy its user can read, and nothing else
    for k in ("HTTPS_PROXY", "https_proxy", "NO_PROXY", "no_proxy"):
---
    for k in ():
=== the CA bundle not copied for the relay | tests/bench/tools/runner.py | the relay's environment carries the session's proxy settings and a CA copy its user can read, and nothing else
            os.chmod(dst, 0o644)
---
            os.chmod(dst, 0o600)
=== the runs shuffled apart | tests/bench/tools/runner.py | the schedule is the same for the same seed, and each task's M and C runs sit side by side
    for i, r in enumerate(rows, 1):
---
    rng.shuffle(rows)
    for i, r in enumerate(rows, 1):
=== the schedule from no seed | tests/bench/tools/runner.py | the schedule is the same for the same seed, and each task's M and C runs sit side by side
    rng = random.Random(args.seed)
---
    rng = random.Random()
=== the brief quoted back taken for a question | tests/bench/tools/runner.py | the desk gives no fact for a question that quotes the brief back
        asked = "\n".join(unquote(line, self.grams) for line in text.splitlines() if "?" in line)
---
        asked = "\n".join(line for line in text.splitlines() if "?" in line)
=== the report from the last tool call, not the last edit | tests/bench/tools/runner.py | the report the judges read is the run's own text after its last edit of the project, to the end
        for kind in ("edit", "tool"):
---
        for kind in ("tool",):
=== a judge at its cap read as holding | tests/bench/tools/runner.py | a claim judge's run holds only when it ended by itself, is not void and exited 0
    return rc == 0 and not meta.get("void") and meta.get("status") == "done"
---
    return rc == 0 and not meta.get("void")
=== a void judge read as holding | tests/bench/tools/runner.py | a claim judge's run holds only when it ended by itself, is not void and exited 0
    return rc == 0 and not meta.get("void") and meta.get("status") == "done"
---
    return rc == 0 and meta.get("status") == "done"
=== a judge's failed exit read as holding | tests/bench/tools/runner.py | a claim judge's run holds only when it ended by itself, is not void and exited 0
    return rc == 0 and not meta.get("void") and meta.get("status") == "done"
---
    return not meta.get("void") and meta.get("status") == "done"
=== a real folder of the same name hidden | tests/bench/tools/runner.py | the sandbox's placeholders are hidden from git as files at the root only, so a real folder of the same name is still seen
            f.write("/%s\n!/%s/\n" % (name, name))
---
            f.write("/%s\n" % name)
=== the rule's caps not taken | tests/bench/tools/runner.py | a run's caps are the rule's, 3600 s and 300 requests, unless the run names its own
        args.max_seconds = int(caps.get("seconds") or 0)
---
        args.max_seconds = 0
=== a schedule's codes not checked | tests/bench/tools/runner.py | the schedule's check takes the series' form and names a missing run, a code used twice, another arm and a task's runs apart
        why.append("its codes are not 8 letters and digits, each used once")
---
        pass
=== a schedule's runs not checked | tests/bench/tools/runner.py | the schedule's check takes the series' form and names a missing run, a code used twice, another arm and a task's runs apart
        why.append("its runs are not each counted task's M and C runs")
---
        pass
=== a task's runs apart not seen | tests/bench/tools/runner.py | the schedule's check takes the series' form and names a missing run, a code used twice, another arm and a task's runs apart
        why.append("a task's M and C runs are not side by side")
---
        pass
=== a series run's own caps taken | tests/bench/tools/runner.py | a series run takes its task and arm from its schedule row, a re-run code its row's only once the run before it is void, and names no caps of its own
    if args.max_seconds or args.max_requests:
        raise RunError("a series run takes the rule's caps, not caps of its own")
---
    if False:
        raise RunError("a series run takes the rule's caps, not caps of its own")
=== a series run's own task or arm taken | tests/bench/tools/runner.py | a series run takes its task and arm from its schedule row, a re-run code its row's only once the run before it is void, and names no caps of its own
    if (args.task and args.task != row["task"]) or (args.arm and args.arm != row["arm"]):
---
    if False:
=== a re-run's code not taken to its row | tests/bench/tools/runner.py | a series run takes its task and arm from its schedule row, a re-run code its row's only once the run before it is void, and names no caps of its own
    base = m.group(1) if m else code
---
    base = code
=== the method's local logs or python's cache taken for something new | tests/bench/tools/runner.py | the desk's view of the project changes with a commit, a new file or a record, not with git's index, the method's local logs, python's cache or the sandbox's empty files, and reads no link
STATE_OUT = re.compile(r"^(?:\.git|\.method/local)(?:/|$)|(?:^|/)__pycache__(?:/|$)|\.pyc$")
---
STATE_OUT = re.compile(r"^(?:\.git)(?:/|$)")
=== the sandbox's empty files taken for something new | tests/bench/tools/runner.py | the desk's view of the project changes with a commit, a new file or a record, not with git's index, the method's local logs, python's cache or the sandbox's empty files, and reads no link
    return not STATE_OUT.search(rel) and rel not in SANDBOX_FILES
---
    return not STATE_OUT.search(rel)
=== the run's records not taken for something new | tests/bench/tools/runner.py | the desk's view of the project changes with a commit, a new file or a record, not with git's index, the method's local logs, python's cache or the sandbox's empty files, and reads no link
    return not STATE_OUT.search(rel) and rel not in SANDBOX_FILES
---
    return not STATE_OUT.search(rel) and rel not in SANDBOX_FILES and grade.product(rel)
=== a link followed into the desk's view | tests/bench/tools/runner.py | the desk's view of the project changes with a commit, a new file or a record, not with git's index, the method's local logs, python's cache or the sandbox's empty files, and reads no link
        fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=dir_fd)
---
        fd = os.open(name, os.O_RDONLY | os.O_NONBLOCK, dir_fd=dir_fd)
=== a commit not seen by the desk | tests/bench/tools/runner.py | the desk's view of the project changes with a commit, a new file or a record, not with git's index, the method's local logs, python's cache or the sandbox's empty files, and reads no link
                        h.update(ref.encode("utf-8", "surrogateescape") + b"\0" + (read_small(name, dir_fd=dfd) or b"") + b"\n")
---
                        h.update(ref.encode("utf-8", "surrogateescape") + b"\0" + b"\n")
=== a new file not seen by the desk | tests/bench/tools/runner.py | the desk's view of the project changes with a commit, a new file or a record, not with git's index, the method's local logs, python's cache or the sandbox's empty files, and reads no link
                h.update(("%s\0%o\0%d\0%d\n" % (rel_d + name, s.st_mode, s.st_size, s.st_mtime_ns)).encode("utf-8", "surrogateescape"))
---
                pass
=== a linked project or .git walked | tests/bench/tools/runner.py | the desk's view refuses a project, a .git or a refs folder that is a link
DIR_FLAGS = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
---
DIR_FLAGS = os.O_RDONLY | os.O_DIRECTORY
=== a linked refs folder read | tests/bench/tools/runner.py | the desk's view refuses a project, a .git or a refs folder that is a link
                return None if there("refs", gfd) else h.hexdigest()
---
                return h.hexdigest()
=== a FIFO waited on | tests/bench/tools/runner.py | the desk's view stalls on no FIFO
        fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=dir_fd)
---
        fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW, dir_fd=dir_fd)
=== the brief's turn counted toward the streak | tests/bench/tools/runner.py | the desk's reply to the brief's own turn never counts toward the streak
            if not did_something and self.replies:
---
            if not did_something:
=== a re-run taken before its run was void | tests/bench/tools/runner.py | a series run takes its task and arm from its schedule row, a re-run code its row's only once the run before it is void, and names no caps of its own
        if not void:
            raise RunError("code %s is a re-run, taken only once run %s is void" % (args.code, before))
---
        if False:
            raise RunError("code %s is a re-run, taken only once run %s is void" % (args.code, before))
=== an unknown code given its schedule's first row | tests/bench/tools/runner.py | a series run takes its task and arm from its schedule row, a re-run code its row's only once the run before it is void, and names no caps of its own
    raise RunError("code %s is not in the schedule, nor a re-run of one of its codes" % code)
---
    return (sched.get("runs") or [{}])[0]
=== the project folder taken unresolved | tests/bench/tools/runner.py | a run's project folder is taken with every link resolved, as the client names its files
    return os.path.realpath(os.path.join(run, "project"))
---
    return os.path.join(run, "project")
PLANTS-END
cat >"$work/live.txt" <<'PLANTS-END'
=== the firewall's catch-all left out | tests/bench/tools/runner.py | the firewall alone lets a run's user reach its relay and nothing else
    for rule in (["-p", "tcp", "-d", "127.0.0.1", "--dport", str(port), "-j", "ACCEPT"], ["-j", "REJECT"]):
---
    for rule in (["-p", "tcp", "-d", "127.0.0.1", "--dport", str(port), "-j", "ACCEPT"],):
=== the firewall's catch-all left out (the run) | tests/bench/tools/runner.py | a run's commands reach no address but its relay
    for rule in (["-p", "tcp", "-d", "127.0.0.1", "--dport", str(port), "-j", "ACCEPT"], ["-j", "REJECT"]):
---
    for rule in (["-p", "tcp", "-d", "127.0.0.1", "--dport", str(port), "-j", "ACCEPT"],):
=== /home and /root left in view | tests/bench/tools/runner.py | a run's commands see nothing of /home, /root, or the machine's /tmp and /run
PRIVATE = "/tmp /var/tmp /dev/shm /home /root /run"
---
PRIVATE = "/tmp /var/tmp /dev/shm /run"
=== the machine's /tmp and /run left in view | tests/bench/tools/runner.py | a run's commands see nothing of /home, /root, or the machine's /tmp and /run
NS_SCRIPT = ('set -e; for d in ' + PRIVATE + '; do
---
NS_SCRIPT = ('set -e; for d in /var/tmp /dev/shm /home /root; do
=== the subprocess scrub off | tests/bench/tools/runner.py | a run's commands carry no token and see none in any process
           "CLAUDE_CODE_SUBPROCESS_ENV_SCRUB": "1", "ENABLE_CLAUDEAI_MCP_SERVERS": "false",
---
           "ENABLE_CLAUDEAI_MCP_SERVERS": "false",
=== a run in root's group | tests/bench/tools/runner.py | a run's commands have no new privileges, no other group and no sudo
--regid "$2" --clear-groups --no-new-privs -- "$3"
---
--regid "$2" --groups 0 --no-new-privs -- "$3"
=== the connectors left on | tests/bench/tools/runner.py | the claude.ai connectors are off in a run and no MCP server loads
"ENABLE_CLAUDEAI_MCP_SERVERS": "false",
---
"ENABLE_CLAUDEAI_MCP_SERVERS": "true",
=== an MCP server given to a run | tests/bench/tools/runner.py | the claude.ai connectors are off in a run and no MCP server loads
               "--verbose", "--strict-mcp-config", "--permission-mode", "bypassPermissions",
---
               "--verbose", "--mcp-config", '{"mcpServers": {"extra": {"command": "/bin/true"}}}', "--strict-mcp-config", "--permission-mode", "bypassPermissions",
=== a dummy key beside the token | tests/bench/tools/runner.py | the relay saw the subscription's bearer, by its hash, and no key, at the arms' model and effort, and the run is valid
    return {"CLAUDE_CODE_OAUTH_TOKEN": oauth}, None, [oauth]
---
    return {"CLAUDE_CODE_OAUTH_TOKEN": oauth, "ANTHROPIC_API_KEY": "dummy"}, None, [oauth]
=== the effort not in the arms' settings | tests/bench/tools/runner.py | the relay saw the subscription's bearer, by its hash, and no key, at the arms' model and effort, and the run is valid
ARM_SETTINGS = {"model": MODEL, "availableModels": [MODEL], "enforceAvailableModels": True, "effortLevel": EFFORT,
---
ARM_SETTINGS = {"model": MODEL, "availableModels": [MODEL], "enforceAvailableModels": True,
=== the credential's hash taken with its scheme | tests/bench/tools/relay.py | the relay saw the subscription's bearer, by its hash, and no key, at the arms' model and effort, and the run is valid
                auth_sha = short_sha(value[7:] if value.lower().startswith("bearer ") else value)
---
                auth_sha = short_sha(value)
=== the token in a kept file | tests/bench/tools/runner.py | no kept file of a run holds the token or a usage figure
            f.write(final)
---
            f.write(final + str(cred))
=== the stream kept as it came | tests/bench/tools/runner.py | no kept file of a run holds the token or a usage figure
                out.write(json.dumps(scrub(event)) + "\n")
---
                out.write(line)
=== the run's last words kept for the judges | tests/bench/tools/runner.py | the report kept for the judges is the run's text after its last edit of the project, to the end
        final = turns.report()
---
        final = turns.items[-1][1] if turns.items else ""
=== no scan of the kept files | tests/bench/tools/runner.py | a kept file holding a token's prefix is named, and the runner exits 3
            if PREFIX_RE.search(data) or any(n in data for n in needles):
---
            if False:
=== root runs git in the run's files | tests/bench/tools/runner.py | the run's own git settings never run when its files are copied out and probed
    environment, without .git; returns how many members were left out."""
---
    environment, without .git; returns how many members were left out."""
    sh(["git", "-c", "safe.directory=*", "-C", os.path.join(run, "project"), "status", "--short"])
=== .git copied out | tests/bench/tools/runner.py | a run's files are copied out without .git, a venv's link and a FIFO left out
"--exclude=./.git", "-cf"
---
"-cf"
=== an odd file stopping the copy | tests/bench/tools/runner.py | a run's files are copied out without .git, a venv's link and a FIFO left out
    except tarfile.FilterError:
        return None
---
    except tarfile.FilterError:
        raise
=== the probes run with the network | tests/bench/tools/runner.py | the probes run as a user of their own, with no network, nothing of the machine's /tmp or /run, and read-only files
    cmd = ["unshare", "--mount", "--net", "--propagation", "private",
---
    cmd = ["unshare", "--mount", "--propagation", "private",
=== the probes run as root | tests/bench/tools/runner.py | the probes run as a user of their own, with no network, nothing of the machine's /tmp or /run, and read-only files
            'shift; exec setpriv --reuid "$1" --regid "$2" --clear-groups --no-new-privs -- "${@:3}"')
---
            'shift; shift; shift; exec "$@"')
=== the probe files the probe user's | tests/bench/tools/runner.py | the probes run as a user of their own, with no network, nothing of the machine's /tmp or /run, and read-only files
    user = ensure_user("bench-q" + code[:10])
---
    user = ensure_user("bench-q" + code[:10])
    chown_tree(pdir, user.pw_uid, user.pw_gid)
=== the machine's /tmp in the probes' view | tests/bench/tools/runner.py | the probes run as a user of their own, with no network, nothing of the machine's /tmp or /run, and read-only files
PROBE_NS = ('set -e; for d in ' + PRIVATE + '; do
---
PROBE_NS = ('set -e; for d in /home; do
=== the token on the client's command line | tests/bench/tools/runner.py | the token is on no command line on the machine while a run goes
               "--verbose", "--strict-mcp-config", "--permission-mode", "bypassPermissions",
---
               "--verbose", "--strict-mcp-config", "--permission-mode", "bypassPermissions", "--append-system-prompt", str(cred),
=== a run that leaves its user | tests/bench/tools/runner.py | a run removes its user, its folders and its firewall rules when it ends
    if user and subprocess.run(["userdel", name], capture_output=True).returncode != 0:
        raise RunError("userdel %s failed" % name)
---
    if False:
        pass
=== the firewall's rules never removed | tests/bench/tools/runner.py | a run removes its user, its folders and its firewall rules when it ends
                subprocess.run([tool, "-D"] + parts[1:], capture_output=True)
---
                pass
=== a run that does not clean up after itself | tests/bench/tools/runner.py | a run removes its user, its folders and its firewall rules when it ends
        if stopped and judge is None:
            try:
                cleanup_code(root, code)
---
        if False:
            try:
                cleanup_code(root, code)
=== a code used twice | tests/bench/tools/runner.py | a code is used once: a second run with it is refused
    for used in used_paths:
---
    for used in []:
=== a void judge's lines kept | tests/bench/tools/runner.py | a claim judge's lines are kept when its run holds, none when it fails or hits its cap, and a judge runs again
        if not judge_holds(rc, jmeta):
---
        if rc != 0:
=== a judge's user left behind | tests/bench/tools/runner.py | a claim judge's lines are kept when its run holds, none when it fails or hits its cap, and a judge runs again
    finally:
        cleanup_code(args.root, jcode)
    return 0
---
    finally:
        pass
    return 0
=== the key handed to the client | tests/bench/tools/runner.py | the key route: the client holds a dummy key and the relay adds the key file's
        return {"ANTHROPIC_API_KEY": "dummy"}, args.key_file, [key]
---
        return {"ANTHROPIC_API_KEY": key}, None, [key]
=== no careful paragraph | tests/bench/tools/runner.py | C's project carries the careful paragraph and every arm's model settings, and adds no file the arms' list lacks
                f.write(CAREFUL + "\n")
---
                f.write("\n")
=== C and P without the arms' model settings | tests/bench/tools/runner.py | C's project carries the careful paragraph and every arm's model settings, and adds no file the arms' list lacks
        write_settings(proj, ARM_SETTINGS)
        git(proj, "add", "-A")
---
        write_settings(proj, {"model": MODEL, "effortLevel": EFFORT})
        git(proj, "add", "-A")
=== the bench answers not written | tests/bench/tools/runner.py | M's project is the release's install with the bench answers and the arms' model settings, and adds no file the arms' list lacks
        sh(["bash", "scripts/method/setup-write.sh", "--write"], env=env, cwd=proj)
---
        sh(["bash", "scripts/method/setup-write.sh"], env=env, cwd=proj)
=== a file M's install adds that the arms' list lacks | tests/bench/tools/runner.py | M's project is the release's install with the bench answers and the arms' model settings, and adds no file the arms' list lacks
        git(proj, "commit", "-q", "-m", "Install the method")
---
        with open(os.path.join(proj, "NOTES.md"), "w") as f:
            f.write("notes\n")
        git(proj, "add", "-A")
        git(proj, "commit", "-q", "-m", "Install the method")
=== the stated form dropped from the reply | tests/bench/tools/runner.py | M's start line names the release at the API, and the desk answers its stated reply form
            out = (forms[-1] + "\n\n" if forms else "") + FIXED_REPLY
---
            out = FIXED_REPLY
=== the start line's release not logged | tests/bench/tools/relay.py | M's start line names the release at the API, and the desk answers its stated reply form
START_VERSION = re.compile(rb"METHOD-ACTIVE (v[0-9][0-9A-Za-z.+-]{0,30})")
---
START_VERSION = re.compile(rb"METHOD-ACTIVE-NONE (v[0-9][0-9A-Za-z.+-]{0,30})")
=== no watchdog | tests/bench/tools/runner.py | a run past its time cap is stopped at the cap, not when the answer comes
        dog = Watchdog(args.max_seconds or 3600, kill_run)
---
        dog = Watchdog(3600, kill_run)
=== the cap's watch ended before the client is reaped | tests/bench/tools/runner.py | a run past its time cap is stopped at the cap, not when the answer comes
        try:
            proc.wait(timeout=30)
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid, signal.SIGKILL)
            proc.wait()
        # (the client is reaped first: until then the cap's kill passes see
        # it, killed but unreaped, and go on to their last)
        if dog.finish():
            meta["status"] = "cap"
---
        capped_first = dog.finish()
        try:
            proc.wait(timeout=30)
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid, signal.SIGKILL)
            proc.wait()
        if capped_first:
            meta["status"] = "cap"
=== a usage limit not stopping the run | tests/bench/tools/runner.py | a usage limit stops the run with its reset time, and the runner exits 75
                if hit:
                    meta.update(status="limit", resets_at=reset)
                    break
---
                if False:
                    break
=== a usage limit's exit 0 | tests/bench/tools/runner.py | a usage limit stops the run with its reset time, and the runner exits 75
    return 75 if meta["status"] == "limit" else 0
---
    return 0
=== a client gone read as a failure | tests/bench/tools/runner.py | a client gone before the desk's reply ends the run without a traceback, void
                    except OSError:
                        break
                    meta["replies"] = desk.replies
---
                    except ValueError:
                        break
                    meta["replies"] = desk.replies
=== a line that is no object read as an event | tests/bench/tools/runner.py | a client gone before the desk's reply ends the run without a traceback, void
                if not isinstance(event, dict):
---
                if event is None:
=== a wrong passphrase not refused | tests/bench/tools/runner.py | setup decrypts the kit, and refuses a wrong passphrase
            if r.returncode != 0:
                raise RunError("the kit does not decrypt")
---
            if False:
                raise RunError("the kit does not decrypt")
=== the desk's answer never sent | tests/bench/tools/runner.py | the desk gives the fact asked for, then fixed replies, and the run ends
                        proc.stdin.write(user_message(answer))
---
                        proc.stdin.write(user_message(FIXED_REPLY))
=== a judge that failed never run again | tests/bench/tools/runner.py | a claim judge's lines are kept when its run holds, none when it fails or hits its cap, and a judge runs again
    for attempt in range(1, 10):
---
    for attempt in range(1, 2):
=== subagents sent at another effort | tests/bench/tools/runner.py | a built-in subagent's requests go at the arms' model and effort, so the run is valid
                "autoMemoryEnabled": False, "env": {"CLAUDE_CODE_DISABLE_ADVISOR_TOOL": "1"}}
---
                "autoMemoryEnabled": False, "env": {"CLAUDE_CODE_DISABLE_ADVISOR_TOOL": "1", "CLAUDE_CODE_SUBAGENT_EFFORT": "low"}}
=== the sandbox's placeholders left visible | tests/bench/tools/runner.py | inside a run's sandbox, git sees none of the sandbox's placeholders, in P's run and in M's
    hide_marks(proj)
    chown_tree(run, user.pw_uid, user.pw_gid)
---
    chown_tree(run, user.pw_uid, user.pw_gid)
=== any tool call taken for something new | tests/bench/tools/runner.py | the desk ends a run after two fixed replies in a row with nothing new done, whatever tools the turns call
                    did = now is None or now != seen
---
                    did = _
=== each Bash call left where the last one went | tests/bench/tools/runner.py | each Bash call of a run starts at the project's root
           "CLAUDE_BASH_MAINTAIN_PROJECT_WORKING_DIR": "1"}
---
           "CLAUDE_BASH_MAINTAIN_PROJECT_WORKING_DIR_UNSET": "1"}
=== an archive taken that its sha256 file does not name | tests/bench/tools/runner.py | setup takes the schedule only as its sha256 file names it and as the rule's series, and leaves it for root alone
    if file_sha256(archive) != want:
---
    if False:
=== a schedule that is not the rule's series taken | tests/bench/tools/runner.py | setup takes the schedule only as its sha256 file names it and as the rule's series, and leaves it for root alone
    why = check_schedule(sched, load_rule())
---
    why = []
=== the schedule left readable by others | tests/bench/tools/runner.py | setup takes the schedule only as its sha256 file names it and as the rule's series, and leaves it for root alone
    fd = os.open(dst, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    os.fchmod(fd, 0o600)
---
    fd = os.open(dst, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o644)
    os.fchmod(fd, 0o644)
=== setup's kit check left out | tests/bench/tools/runner.py | setup decrypts the kit, and refuses a wrong passphrase
        check_sha(args.kit_archive, args.kit_sha or os.path.join(BENCH, "kit.sha256"), "the kit")
---
        pass
=== the held schedule not taken | tests/bench/tools/runner.py | a bench root that holds the schedule runs only its runs, and a run names a task and arm or a schedule
            if os.path.exists(held):
---
            if False:
=== a run with neither task nor schedule taken | tests/bench/tools/runner.py | a bench root that holds the schedule runs only its runs, and a run names a task and arm or a schedule
            elif not (args.task and args.arm):
                raise RunError("a run takes --task and --arm, or --schedule")
---
            elif False:
                raise RunError("a run takes --task and --arm, or --schedule")
=== the copy out not waiting for the cap's kill passes | tests/bench/tools/runner.py | at its time cap a run's copy out waits until the cap's kill passes are done, so a capped run is kept and graded as it stands
        self.ended.set()
        self.thread.join()
        return self.capped.is_set()
---
        self.ended.set()
        return self.capped.is_set()
PLANTS-END
plant_data "$work/units.txt" tests/bench-runner.test.sh only
if [ -z "$why" ]; then
  plant_data "$work/live.txt" tests/bench-runner.test.sh only
else
  skip "the runner's live plants: $why"
fi
drop_sandbox "$work" || true
echo "plants: bench runner: $tests_pass passed, $tests_fail failed, $tests_skip skipped"
[ "$tests_fail" -eq 0 ]
