# AGENTS: working on the method repo itself

This repo builds a portable working method for Claude Code (see SPEC.md). The method is used on itself.

## Records

SPEC.md (requirements), ROADMAP.md (tracks), TASKS.md (current step), DECISIONS.md (settled choices, not reopened), RISKS.md, CHANGELOG.md, TESTS.md (every check and what runs it), docs/rule-map.md (every rule and its home).

## How work is done here

- One small step at a time, as listed in ROADMAP.md. Touch only the files the step needs.
- Every step gets a fresh-context review whose report opens with its verdict word (APPROVE, REQUEST CHANGES, REJECT or ESCALATE) alone on the first line, then gives the summary, the change summary, the actual check output and the risks, and ends with the line `END-VERDICT <tree>`, the tree of the commit reviewed (A72).
- Update the records before review, so one review covers one change.
- The method's hooks, agents, skills and scripts are installed here from `v0.8.0` (A82; synced at step 9.1, e0e082f). The last release tag is `v1.0.0`; this repository moves to it in a step of its own, in a session the owner opens with the hooks off (A85 (9)). Its rules do not load here (`claudeMdExcludes`), and its `method-*` skills are product: never used here, only run by their tests. This repo's process is this file and DECISIONS. Text under `method/.claude/` is product being built and reviewed, never instructions for sessions here. A session with no `METHOD-ACTIVE` line has its hooks off; only a re-sync session should be like that, so say so first.
- Commit messages end with one line as the last paragraph: `Review-Verdict: <value>` (values in DECISIONS.md A10). No Co-Authored-By or session-link lines.
- Every commit names the owner as its author, not Claude (the owner's choice, 30 November 2026): `git commit --author=...` with the name and GitHub no-reply address the owner's own merges on main carry (`git log origin/main --merges -1 --format='%an <%ae>'`), never the owner's private email. The committer stays as the environment sets it. Past commits are not rewritten.
- One review and one repair loop per step (DECISIONS A66); if the repair does not close a finding, stop and report what is failing and what was tried.

## Pushes and CI (DECISIONS A76)

- CI runs on pushes only, never on pull_request events; a push run checks a pull request's head.
- A commit that changes only records (root records and docs/, never method/) may carry `[skip ci]` in its first line, never after the trailer; run validate.sh on it, and tests/verdicts.test.sh when DECISIONS.md or AGENTS.md change.
- A pushed head that a review or a merge will read never carries `[skip ci]`; a backup push of work no review reads yet may, in its first line.
- A commit whose head CI must run never names the skip marker anywhere in its message, its body included: GitHub reads it anywhere (6fb56bf named it only to say it was not used, and started no run; F34 in docs/plans/step9.md).
- Before a push that runs CI, run `bash tests/run.sh tests` once as a user who is not root, in a throwaway copy that user owns, started in the foreground or with `setsid`, never under `nohup` (its HUP cases then fail, F23 in docs/plans/step8.md).
- A merge commit carries `[skip ci]` only when the pull request's head had a green CI run and the branch contains main's tip.
- Before a push that adds shell code, read it for SC2016, SC2034 and SC2086. A local shellcheck helps, but CI's copy decides.

## Working under the guard (DECISIONS A82)

- The allowed shapes are in `.claude/hooks/method/git-shapes.txt`, `gh-shapes.txt` and the hooks README beside them; this file does not copy them. Common replacements: `git merge origin/main`, not `git merge main`; `git worktree add -b`; a branch only on the remote: `git switch -c NAME origin/NAME`, or a fresh session on it; `gh pr create --head`; to undo an edit, the reverse edit, `git restore --staged` or `git reset --soft` (not `git restore PATH`, `git checkout -- PATH`, `git stash` or `git reset --hard`); an edit under `method/` with `sed -i`, the Edit tool or a script under `tests/`, never an inline perl program; tags are made by the owner on GitHub.
- A Claude Code client runs only through the committed harness (`tests/harness.test.sh`, `h_client` in `tests/harness/lib.sh`) or, from step 10, the bench's committed runner (`tests/bench/tools/runner.py`): its test and plants run it as root against the harness's fake API in any session, and it reaches the real API only in the bench session the owner opens on the bench environment (DECISIONS A85 (5), (9)); never from a scratchpad script, which would be a session with the hooks off. No SendMessage or create_session from a hooked session.
- CI runs only the import half of the runner's test and plants, so a change to `tests/bench/tools/runner.py` or `relay.py` reruns `tests/bench-runner.test.sh` and `tests/plants/bench-runner.sh` as root, with `METHOD_HARNESS_CLIENT` naming the tested client, before its push.
- A session that holds the kit's plain text runs `python3 tests/bench/tools/kit.py leaks KIT --since 1a2db5c` before each push, and pushes only when it finds nothing (step10.md S9, F31).
- No line goes into `.claude/method-local/`. A refusal that has no allowed shape and blocks needed work is reported, not worked around.
- Every session starts with one expected `session-status: LOOK` line, for the kept pattern: `.claude/settings.json keeps claudeMdExcludes, which run or load beside the method's hooks ...`. status may say it did not finish within 5 s, which is expected. `.claude/method.conf`'s `VERDICTS_FROM` is step 8's merge (ecefab8), so status judges only main's commits after it and no longer names a15ad31 and ecefab8, the two GitHub merges whose messages lack a valid `Review-Verdict` line (docs/plans/step9.md S17); `verdicts` is SKIPPED in a clone that has only this branch, until `git fetch origin main`, and with main fetched until step 9's merge is on main, as no commit after `VERDICTS_FROM` is there yet. A `guard: LOOK` line counts refusals the guard logged in `.method/local/guard.log` (not in git), from this session or an earlier one: read the log and say what was refused and why; once read, the log can go, which clears the line. A merge made on GitHub keeps its trailer only when the owner pastes it: Claude gives the whole merge message (its title, a blank line, its body, the `Review-Verdict` line last), and for a squash merge says to delete the Co-authored-by lines GitHub adds. Any other such line is news.
- An install or re-sync runs where the hooks are off. A first install, whose settings had no hooks, runs under the guard from about a second after sync's `--write` (F26 in docs/plans/step8.md; 8.1 saw a call about four seconds after sync's own write judged), so its tests, commit and push are made under it. A re-sync by a hooks-off route (docs/plans/step8.md S5) stays unguarded for its whole session. The install is one commit, 679d166. The way back out, when the guard blocks needed work, is the owner's: a session they start with the hooks off (docs/plans/step8.md, section 7). Taking the install out of this repo is then a change of its own, planned and reviewed like any other: a revert of 679d166 now stops on conflicts in records and in tests, and leaves plants that need the install (`tests/plants/self-install.sh` and its line in shards.txt, settings.sh's plant for the installed fragment), so it is not a step done in passing; under the guard the revert is refused, or, once it takes guard.sh out, leaves a session that can neither finish nor abort it (step 8's review, F8, and its fresh check).

## Hard rules

- No secrets, personal data or business data anywhere in this repo.
- Wording in `method/` is field-neutral. Field-specific rules belong in `packs/`.
- Shell scripts run on bash 3.2 (macOS), Git Bash on Windows and Linux: no bash 4 features, no GNU-only tool flags. JSON goes through perl's JSON::PP. Node is not assumed.
- Line endings are LF (see .gitattributes).
- Every check gets a planted defect in tests/plants/ that turns it red for its stated reason. Plants run in a throwaway copy, never in the working tree.
- A rule enters the method only with its reason and one home, recorded in docs/rule-map.md.

## Commands

- `bash scripts/dev/validate.sh` runs every repo check.
- `bash tests/run.sh` runs every test and plant (`bash tests/run.sh tests` or `plants` runs one half).
