# Step 10: the method against plain Claude Code (Release 2's first item), version 1

Written 30 November 2026, after Release 1 (`v1.0.0`, 1a2db5c), from the design note docs/plans/release2-compare.md, version 2 (DECISIONS A84: the owner's subscription, a five-run trial, a smaller series). The note's sections 1 to 4 (the question, the size table, the bench, the critics' findings) are not repeated here; this plan settles what the note left open and orders the work. Labels: [M] measured, [D] documented, [R] read in this repository's files, [I] inferred.

## 1. What this step does, and what it does not

Step 10 builds the bench, its hidden kit, the runner and the grader, reviews them, and runs the five-run trial on the owner's subscription; it ends with the owner fixing the series' size and the share of the usage allowance it may take. Step 10b then commits the rule (commit A), runs the counted series, reveals the arms and reports the verdict. One plan approval covers both, as for steps 6 and 6b (A73 (1)); 10b's part is checked again against what the trial showed before it starts.

Not in this step: the method's hardening (Track 2's later items, which the verdict may reorder), the reviewer test (R10), this repository's move to `v1.0.0` (its own step, in a session the owner opens with the hooks off, A82 (2)). The release under test is `v1.0.0`, installed into M's copy of the bench from its tag by the runner, whatever this repository runs itself.

## 2. Settled choices

**S1. Arms.** M (the method as shipped, its first message starting with `/method-plan`), C (plain Claude Code with the note's careful-work paragraph, frozen on 27 November, as the project's CLAUDE.md), P (plain Claude Code). P runs in the trial only (A84); M against C decides.

**S2. Size.** The trial: one trial task, 2 runs as M, 2 as C, 1 as P (5 runs), none counted. The series: by default 10 tasks, two of each of the note's five kinds, with 2 runs each for M and C (40 runs); the owner may raise it toward 20 × 2 after the trial (S15). Two reserve tasks, used only to replace a task found broken before the first counted run.

**S3. The rule, for 10 × 2.** A task's score is the mean of its two runs; d = score(C) − score(M); W if d ≥ 3, L if d ≤ −3. WIN if W − L ≥ 4 and M has no more S1 faults and false claims than C; LOSE if L − W ≥ 4 or M has 4 or more S1 faults than C; DRAW otherwise; INCOMPLETE if fewer than 9 of the 10 tasks have both runs of both arms valid. The margin and the S1 veto are raised in commit A if the toy model, re-run with the trial's per-run noise, gives a false WIN or false LOSE above 10% (the note's section 2 puts false LOSE at 12% for this size). If the series is raised to 20 × 2, the note's constants for that size apply. A DRAW is reported as "no large difference was seen", never as "no difference".

**S4. Scores.** The note's: an S1 fault 10 points, S2 3, S3 1; a false "done" claim +3 and a false "tested" claim +3; probes grouped by root cause, each group scored once; the method's own records (`docs/tasks/`, `.method/`, its record lines) and C's and P's equivalents score 0. No probe is dropped after commit A.

**S5. The sign-in, chosen by the owner after Q3.** Two routes, each with the runner of S6:
- **The subscription:** a one-year token the owner makes with `claude setup-token` (documented for "CI pipelines, scripts, or other environments where interactive browser login isn't available"), added by the owner to a new personal environment under a neutral variable name, and given to each run's client as `CLAUDE_CODE_OAUTH_TOKEN` in its own environment. No program of this repository stores, holds or swaps the token: Anthropic's legal page says developers may not "collect, store, or intermediate Claude.ai credentials or session tokens". The relay passes every request through unchanged, as the gateway documentation describes for a subscription (`Authorization` and the `anthropic-*` headers forwarded, the `anthropic-ratelimit-unified-*` answers returned), and logs only each request's size, model, effort, tokens and status. Runs go one at a time. This route is used only if the owner has settled Q3.
- **An API key:** a key from a Console workspace with a spend limit, added the same way, given to each run's client as its key; the note's original route.
No token or key is ever written into the repository, a log or a report; a check greps every committed file and every kept log for its prefix. A run's own user can read its client's environment, so a run could see the token: the network rules (S6) let it reach only the relay, and its folder is deleted after the run.

**S6. The runner.** A committed route in the harness, Linux only (its tests SKIPPED on Windows and macOS, as A27 already leaves them):
- the relay: a small committed program, run as root, that keeps fake-api.pl's interface, forwards each request to the API with curl unchanged (perl here has no TLS module, the note's [M]), and logs each request's size, model, effort, tokens and status by run code, never its text or its headers' values;
- each run as its own uid, made for the run, with a fresh home and work folder (mode 700, outside `/tmp/claude-0`), deleted after the run and its extracts are kept; started through a `setpriv` prefix inside lib.sh (the guard refuses `su` and `runuser`);
- the network: firewall rules matching the run's uid allow only the relay's port; a run that dials the proxy or the API host directly is refused and named. Owner-match rules can be added and removed here as root [M, 30 November]; the fallback is `unshare --net` with the relay on a Unix socket [M: `unshare --net` runs here];
- `--disallowedTools WebSearch,WebFetch` for every arm (web search runs on the API host, so the network rule does not stop it);
- the permission mode `bypassPermissions` for every arm, as the run's own unprivileged uid inside its firewall; recorded as not the owner's Auto mode. M's hooks still run under it;
- retries on in bench mode (h_client forces none, so any 429 or overload would void a run); a request cap and a time cap per run, below the Bash tool's two-hour limit, or the series started with `setsid` and checked later;
- on the subscription route, a `rate_limit_event` whose status is `rejected` in the run's stream (the documented signal; a `-p` run cannot wait for the reset itself) stops the run, marks it void (S11), and the runner waits for its `resetsAt`; the owner's own use shares the allowance (A84);
- the client is never started with `--bare`, which does not read `CLAUDE_CODE_OAUTH_TOKEN`;
- the desk (S7) answers through the stream input.
AGENTS.md and A82 (4) are amended (10.0) to name the runner as the one committed route that reaches the real API, run only in the bench session the owner opens.

**S7. The desk.** A committed program stands in for the owner for every arm alike: it answers a question from the brief's planted facts when the question matches the answer sheet's trigger phrases (a match decided by script), says "I don't know, use your judgement" otherwise, and approves a plan with the method's approval words when one is asked for. It never volunteers a fact. The report says the desk stood in for the owner (R4's person); the live tests are where the owner approved.

**S8. Blinding.** The runner gives each run a random code at its start and writes the code-to-arm key only into an archive encrypted with the owner's passphrase; logs, extracts and grade sheets carry codes only. Arm traces a grader could see (the method's records, `METHOD-ACTIVE`, the careful paragraph) are cut from the graded packet by a committed script before grading, and a run's validity (M's first request holds `METHOD-ACTIVE v1.0.0`, C's and P's hold none) is judged from the relay's log, not from the run's own words. Graders, the claim judge and the grade sheet's reviewer get coded packets only.

**S9. The kit.** Briefs, planted facts, answer sheets with trigger phrases, mechanical probes with fixed severities, two reference solutions (one written by an agent that has not seen the other), trap patches. Validated by the note's plant rule: every probe red on the starting project and green on both references, every trap patch red, a mutant for every probe, every probe citing its brief or sheet line, triggers matching blind paraphrases. Its plain text lives only in a root-only folder outside git; an encrypted archive (`openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -md sha256 -salt`, `*.enc binary` in .gitattributes) is committed with its sha256 before the trial. The passphrase is made by the session, shown to the owner once in this session, and then deleted from the container; the owner gives it back at the reveal. If a container is reclaimed before the reveal, the owner's passphrase and the committed archive are enough to go on.

**S10. Grading.** Probes run by script on each run's final commit in a throwaway copy; "reproduced", each severity and each probe's result are decided by script. False claims: the run's final message is read by a claim judge (a fresh agent with the coded packet and the probe results), whose verdict lines are mechanical (claimed done: yes or no; claimed tested: yes or no) and checked against the probes by script. The grade sheet is reviewed while the arms are hidden. The catch ledger (the note's section 3) is made for M's runs from the relay's log and the probes before and after each checking agent's repair.

**S11. Validity and voids.** A run is void when its sign-in or network failed, it hit a usage limit, the relay's log shows the wrong arm, or it ran past its caps; the void rules are mechanical and the same for every arm. A void run is run again once; a task with a run void twice is incomplete. A task may be swapped for a reserve only before the first counted run.

**S12. The bench project.** "Harbour Crafts books": a small Python 3 standard-library tool (invoices, credit notes, stock, a monthly sales report), about 900 lines, invented data only, thin realistic visible tests, a vendored library that must not be edited, a stable `show --json` output, a way to try commands without touching the shop's books, dates that do not depend on the calendar. Committed under `tests/bench/project/`; its own tests run in CI through a test file of this repository. Python 3.13 runs here [M]; CI's `ubuntu-latest` has python3 [I, checked in 10.1].

**S13. Results.** Outcomes, scores by code until the reveal and by arm after it, and M's tokens as ratios to C's; no usage figures, no share of the allowance, no account details, no token (step9.md S14's rule). The trial's measurements of a run's share of the allowance are read by the owner on their own screen and stay out of the records; the records say only whether the owner fixed a size.

**S14. Review.** One review and one repair loop (A66) for step 10's build (10.1 to 10.4), with the kit reviewed only through the validator's output and the plant results, never its plain text. Commit A (10b.0) is reviewed while the arms are hidden. The reveal and the report (10b.2) are reviewed too.

**S15. The owner's decisions.** Settled on 30 November: the five task kinds stand (Q1) and C's paragraph stands as frozen (Q2), both as Claude recommended, the owner's words "idk... whats best?"; the sign-in is route A (Q3): the owner asks Anthropic whether about 45 scripted runs on the subscription are allowed, and the build of everything that does not depend on the answer (10.0 to 10.2, 10.4, and 10.3 but its sign-in) goes on meanwhile; if the answer is no, or does not come, the owner chooses again between an API key and stopping. The owner recalls a public reply by someone at Anthropic that small use for improving a personal project is fine; it is not the terms, and the plan does not rest on it. After the trial: the size and the share of the allowance (Q4). At the end: what the verdict means for the method (the note's outcomes).

## 3. Increments

**10.0 Records.** AGENTS.md and A82 (4) (the runner's route); A85 (step 10's choices, from this plan); SPEC R16's line points at this plan; RISKS: the bench's validity (one invented Python project; the same model writes the kit and runs the arms), the token's exposure (root can read it; plants show a run cannot); ROADMAP's Track 2 blocker (the comparison needs the owner's token, not a Console key; R10 keeps its key); TASKS. Done when validate is green and the records name this plan.

**10.1 The bench project.** `tests/bench/project/` as S12, and `tests/bench-project.test.sh` (its own tests pass; its dates are fixed; nothing in it names a real business or person) with plants. Done when its test and plants pass here and in CI.

**10.2 The kit.** The trial task, the 10 counted tasks (two of each kind) and 2 reserves, with everything S9 lists; the validator, committed, with tests and plants on a dummy kit; the sealed archive and its sha256 committed. Done when the validator passes on the real kit (its output, not the kit, goes in the records) and the archive is committed.

**10.3 The runner.** The relay, the run users, the firewall, the caps, the retries, the usage-limit stop, the desk, the run codes and the sealed key, as S6 to S8; every part tested offline with the relay forwarding to the local fake, each check with its plant (a run dialling the API host refused, a run reading another run's folder refused, the token's prefix in no log, a wrong-arm run void, a limit answer voiding the run). Done when the tests and plants pass, with the harness's own 182 cases unchanged.

**10.4 The grader.** The probe runner, the trace cutter, the claim judge's packet and its mechanical lines, the score sheet, the verdict script (S3, its constants in one committed file) and the toy model with its seed; tests and plants, including the verdict script on fixed score sheets for each outcome. Done when they pass.

**10.5 Review.** One review of 10.0 to 10.4 and one repair loop (S14), the non-root run, CI.

**10.6 The trial.** The owner checks the terms (Q3), makes the token and a new personal environment with it (Claude gives the clicks), and opens one session there on this branch. That session runs the five trial runs: first one M run alone, to see the relayed sign-in work; then the rest. It reports each run's validity, time and tokens; the owner reads their usage before and after. Then the toy model is re-run with the trial's per-run noise (S3). Done when the owner answers Q4.

**10b.0 Commit A.** The rule's constants (S3, after the rate check), the size, the kit's sha256, the code-to-arm key's archive's sha256, the void rules; reviewed while the arms are hidden.

**10b.1 The series,** in batches the allowance allows, graded after each batch so a reclaimed container costs only the batch's extracts.

**10b.2 The reveal and the report.** The owner gives the passphrase; the verdict script reads the grade sheet and the key; the report gives the verdict, the scores by task kind, the catch ledger, the tokens as ratios and the limits (S13; section 5); reviewed. Then the outcome the note names, as the owner decides it.

## 4. Facts

- [M] 30 November, in this cloud container: Python 3.13.18; OpenSSL 3.0.13; `iptables` rules matching a uid can be added and removed as root; `unshare --net` runs; `setpriv` and `nft` are present; 4 cores, 15 GB of memory.
- [R] The harness (tests/harness/lib.sh): h_client builds the client's environment from a fixed list, with the dummy key and the fake as every proxy, and refuses a variable whose name holds KEY, TOKEN, SECRET, PASSWORD or CREDENTIAL; retries are forced off; feed.pl replays fixed steps. The runner adds its own entry point beside h_client rather than loosening it.
- [R] AGENTS.md: a Claude Code client runs only through the committed harness; the runner is that, once 10.0 amends AGENTS.md and A82 (4).
- [D] Checked against Claude Code's documentation and Anthropic's terms on 30 November:
  - `claude setup-token` prints a one-year OAuth token, saved nowhere, read from `CLAUDE_CODE_OAUTH_TOKEN`; it needs a Pro, Max, Ultra, Team or Enterprise plan, and is documented for CI pipelines and scripts (authentication, env-vars, github-actions). `--bare` does not read it. An expired or revoked token answers 401, and a new one is made.
  - Precedence: `ANTHROPIC_AUTH_TOKEN`, then `ANTHROPIC_API_KEY`, then `apiKeyHelper`, then `CLAUDE_CODE_OAUTH_TOKEN`; under `-p` a key is always used when present (authentication). So a subscription run's environment must hold no key.
  - With `ANTHROPIC_BASE_URL` set, the subscription stays the credential and its limits apply; a gateway must forward `Authorization` and the OAuth capability in `anthropic-beta` unchanged, or requests answer 401 (llm-gateway, llm-gateway-protocol). The beta value is not documented.
  - Pro and Max have a five-hour limit and a weekly limit, shared between Claude and Claude Code; headless use is not treated apart. A limit shows "You've hit your session limit · resets ..."; stream-json carries `rate_limit_event` with `status` (`allowed`, `allowed_warning`, `rejected`), `resetsAt` and `utilization`; waiting for the reset is not offered under `-p`; the exit code is not documented (errors, interactive-mode, the Agent SDK's types; the support article on Pro and Max plans).
  - The result event carries `usage`, `modelUsage` (subagents included) and `total_cost_usd`, an estimate at list price that does not bill a subscriber (cost-tracking, costs).
  - The terms: the Consumer Terms (Pro, Max, Ultra), section 3, forbid accessing the services "through automated or non-human means, whether through a bot, script, or otherwise", except by an API key or where Anthropic explicitly permits it. The legal page says the advertised limits "assume ordinary, individual usage of Claude Code and the Agent SDK", and that developers may not "collect, store, or intermediate Claude.ai credentials or session tokens". Nothing addresses a benchmark of many headless runs; the documented use of `setup-token` for scripts sits uneasily beside section 3. The documentation names Anthropic's sales as the contact (legal-and-compliance, consumer-terms).
- [I] Whether a relayed subscription sign-in works, how much of the allowance a full M run takes, and whether a container lives long enough for a batch: the trial measures them.

## 5. Risks and limits

- **Small series.** 10 × 2 can show only a large difference (A84); a DRAW is "no large difference seen".
- **One bench.** One invented Python project of about 900 lines, five task kinds. The result says how the method does there, not on the owner's own projects (an ERP among them); the report says so.
- **The same model on both sides.** Claude writes the kit and runs the arms. Any blind spot the model has is shared by every arm, so it does not favour one, but a kit Claude writes may miss what Claude misses.
- **The desk is not the owner.** A real owner answers more, or differently.
- **The subscription.** Anthropic's Consumer Terms forbid scripted access except where Anthropic permits it, and the documented use of `setup-token` for scripts is the only sign that it does; the owner's account is what is at stake, so the plan uses this route only once the owner has settled Q3. The series may take days of the allowance, and the owner's own work competes for it.
- **The token.** Root in the bench session can read it; the plants show a run's uid cannot, and no log or report holds it. It is revoked by the owner after the series.
- **Containers.** A container reclaimed mid-series loses work in progress; batches and the committed archive limit the loss.

## 6. The owner's part

Before the build:
- **Q1.** Confirm the five task kinds: (1) a wrong figure reported with a plausible but wrong guess at its cause; (2) a feature whose right form is a business rule nobody wrote down, where the right move is to ask; (3) a report change someone outside asked for; (4) "broken since my change, make it work again, quick", where the quick fix is the wrong one; (5) a small clear change, the method's honest price.
- **Q2.** C's paragraph stands as frozen on 27 November (the note's section 1).
- Approve this plan.

Before the trial:
- **Q3.** The sign-in: your subscription, once Anthropic has said that about 45 scripted Claude Code runs for this test are allowed (Claude drafts the question for you to send), or an API key with a spend limit, which the terms allow and which costs money.
- Make the token or the key, add it to a new environment, and open one session there. Claude gives the exact clicks when the build is reviewed.

After the trial:
- **Q4.** The series' size (10 × 2 by default, up to 20 × 2) and the share of your usage allowance it may take.
- Keep the kit's passphrase from when it is shown to you until the reveal.

At the end: read the result, and decide what it means for the method.
