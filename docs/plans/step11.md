# Step 11: diagnosing the comparison's LOSE

Written 4 December 2026 on `claude/step9-compare` at d21ed4a, from DECISIONS A89 and docs/bench/report.md; a draft for the owner's approval. Scoped by six fresh readers of the kept results, the method and the records, three drafts from different angles and a judge; its leading fact re-derived by a separate script. Labels: [M] measured (the script named), [D] documented, [R] read in this repository's files, [I] inferred. Scripts named `s11_*.py` are one-off, in the session's scratchpad, run with `python3 -I`, printing codes, ids and counts only.

## 0. In plain words

The method lost on points and cost about 15 times as much (docs/bench/report.md). A first look at what the series kept found something the report missed: in every one of M's scored runs, the tree the bench graded did not hold the run's own code change, and in every one of M's runs with no points it did [M]. In the scored runs M finished its change, left it on its task branch for you to merge, as the method says, and then, after the stand-in for you replied "Yes, go ahead as you judge best.", started a second piece of work on a new branch cut from main, and ended there; the bench graded that branch. So M's points may say more about how the bench met the method than about M's code. The cost is real either way: M's runs that ended by themselves still took about 9 to 12 times C's requests, tokens and time [M].

This step finds out which is which, from what the series kept, with no new runs. It grades each run's delivered change as a labelled line beside the sealed result, splits the cost by part of the method, lists the method's misfires, and ends with a card for your decision under SPEC R16: keep the method as it is, repair it, simplify it, or measure again. Even if every one of M's points turned out to be the bench's, this series cannot read WIN: C lost points on only two tasks, so M can win at most one (section 4, D2). The best it can read is "no large difference seen", at many times the cost.

Claude built the method, ran the bench and now judges it, after a first look at the data. So this plan fixes every measure and what each result would mean before the measures run, lets the probes and scripts decide, reports every run, and has the result attacked by a fresh agent before you read it.

## 1. What this step does, and what it does not

It answers three questions for R16 (A89 (1)):
- **R16-a.** Is the LOSE about the method's work, or about how the bench met it?
- **R16-b.** What does each part of the method cost, and what did it catch or cause?
- **R16-c.** What would a fair second measurement need?

It produces `docs/bench/diagnosis.md` (the report, with a decision card), content-free tables under `docs/bench/diagnosis/` (codes, ids, counts and ratios), labelled lines E, E8 and H beside the sealed result, a correction note at the top of docs/bench/report.md, and the record of your decision.

It does not: start a Claude client, the runner's run route or the relay, or run a claim judge (unless Q2 says otherwise); change `method/`, the grader, the kit, the rule or any committed sheet (A87 (3)); replace the sealed INCOMPLETE or your LOSE (A89); repair or simplify the method (a later step, with its own plan); touch AGENTS.md (7,979 of its 8,000 bytes [M]). No rule is dropped (SPEC R14).

## 2. Settled choices

**S1. Measures fixed first.** Your approval fixes section 4's measures, their definitions and what each result would mean; the plan's commit dates them. Section 6's figures are leads from the scoping, each re-derived before the report uses it. A measure added after the step starts goes under "Added after seeing the data" in the report, never among the fixed ones. Why: the step is after the fact, and Claude is judging Claude's method.

**S2. Every run reported.** All 46 sheet lines (the 6 voids with what each keeps) and the labelled 2bb957fdst; no example without the full table; no claim about a task kind, with 2 runs a cell.

**S3. Kept data only.** A labelled line that changes a run's tree keeps that run's own claims.json and tested result; only the probes and points are computed again. No claim judge runs (A89 (2)).

**S4. The sealed result stands.** Every new count is a labelled line, made by script through the unchanged `grade.py`, both arms by one rule (A87 (3); A88's labelled lines).

**S5. The kit by script only.** The kit is used only through `runner.prepare` (a task's starting project), `runner.py probe`, `grade.py score` and a replay of `runner.Desk`, in scripts that print only ids, severities, groups and booleans. Nobody reads a brief, an answer sheet, a probe, a set-up patch or a trap; the reserve tasks stay closed; rebuilt trees stay under `/srv/bench`; `kit.py leaks KIT --since 1a2db5c` runs before each push. Why: step 10's S9; studying the traps would also spoil this kit for a second measurement.

**S6. The runs' output is untrusted.** Replays are Python string operations on copies; probes run only through `runner.py probe` (its probe user, no network); root never runs git or a run's code in a tree that holds a run's writes. Why: step 10's S10.

**S7. One definition per count.**
- A request: an answered `/v1/messages` line in the relay's log, given to the thread whose stream request has the same three input-token counts (input, cache creation, cache read); a sub-agent's final answer, which has no stream event, to the open sub-agent whose context it continues. Output tokens from the relay only (the stream's are start-of-answer values).
- A gate run: a main-thread Agent call whose `subagent_type` is `method-*`; its verdict is the word alone on its answer's first line.
- Phases: plan (to the first `Approved:` line in a plan); tests first (to the first edit of the project's code); build (to the first review packet, non-tester gate or method-finish); first finish (to the main thread's first switch away from that branch); second task; after the cap (the bench's overhead, kept apart).
- A guard refusal: an error tool result naming `guard G<n>`.
- The project's paths, edits and test runs: `grade.py`'s own rules.

Where the scoping's readers counted differently (166 to 207 refusals; 4,679 to 4,690 linked requests; 3,762 or 3,772 s after the caps), the report gives S7's count and the range beside it.

**S8. Bench, method or both.** Each cause found is classed: bench, if it cannot arise in your own use (no remote, the desk's fixed reply, the caps, grading the final working tree); method, if it arises from the method's text or scripts in any project; both, if a bench condition sets off a behaviour of the method. Starting unasked work after a finished change is "both" unless shown otherwise: in your use, a change left unmerged while unasked work starts also costs [I]. Why: blaming the bench is the likeliest self-serving error.

**S9. The cost apart from the points.** No finding about the points excuses the cost. Tokens appear only as shares and ratios; no usage, allowance or rate-limit figures (step 10's S13).

**S10. Readers and the attack.** Scripts classify. A classification by hand (a shell write's target; whether a "tested: no" is a misread) is made by two fresh readers who do not see the arm or the probe results; only their agreements count. No Claude reader decides what a gate "should" have caught: the probes decide. Before the report, a fresh adversary gets the tables and the draft and argues that the LOSE stands; the report answers each point.

**S11. Scripts are one-off,** `s11_<area>_*.py`, listed in the report with their sha256; their content-free outputs are committed. They are not checks, so nothing goes under `tests/` and no plant is due (10b.2's precedent; the review re-derives every figure). A second script, written apart, recomputes the presence test (D1), E's points and the request counts.

**S12. Process.** One review (a reviewer and a security check) and one repair loop (A66), reported as A72 asks; commits as A76 asks, the owner as author; `bash tests/run.sh tests` as a user who is not root, in a throwaway copy, before the push CI runs on; CI on the head the review reads.

## 3. The rebuild

A run's **delivered tree** is the branch that holds its first edit of the project's code, as that branch last stood. It is built on `runner.prepare`'s starting project for the run's task and arm, under a labelled code (the 2bb957fdst pattern; `runner.CODE_RE` takes 6 to 12 lowercase letters and digits [R]), by the first route that works:
1. **Replay:** the run's Edit and Write calls on the project's paths made on that branch, in stream order, each old text matching exactly once.
2. **Packet:** the branch's last review packet (`.method/local/packet-<tree>.txt`; a "since last review" packet chained onto its base), its diff un-escaped and applied, then later writes on that branch replayed on top.
3. Else **unknown**: after a shell write to a project path, or a git command that rewrites the project's files other than a branch switch (restore, stash, reset, apply, a path checkout, a merge that is not a fast-forward).

The same routes rebuild the tree each gate read (its id in `.method/local/gates.log`).

**Checks before any probe.** V1: for all 40 valid runs, the replay of the branch each run ended on equals its graded tree on the project's paths, byte for byte (this tests the replay against trees we have). V2: where a whole-change packet exists, the replayed tree's files equal the packet's post-image. A run that fails V1, or is unknown, is read both ways (as graded; as if every probe passed), and each count takes the bound less favourable to M.

## 4. The measures, with what each result would mean

| ID | Measure | What the result would mean |
|---|---|---|
| D1 | Both arms: is the last edit of each project file, made on the delivered branch, in the graded tree? The branch each run ended on; its merges | Every scored M run lacking its change, and every zero-point run holding it: the sealed points describe absent changes. A scored run holding its change has a fault of its own |
| D2 | **E**: variant D with each run whose delivered tree differs from its graded tree graded on its delivered tree (run 32's first try included). **E8**: the same on the sealed result's 8 complete tasks. **H**: E without the misreads S10 confirms | By rule.json (LOSE at L − W ≥ 4, or M's S1 faults 6 above C's): E still LOSE, M's delivered changes lost on their own. L − W at most 1 and no veto: the LOSE on points came from grading trees without M's change. 2 or 3: a smaller loss. WIN is out of reach while C's lines stand: C scored only on c04 (mean 1.5, under the task margin of 3) and c08, so W is at most 1 [R, the sheets and rule.json] |
| D3 | Per M run, the request number of each milestone: plan approved, first code edit, each gate's answer, done-check, push refused, finished report, the desk's reply after it (a fact, the fixed reply, or the fixed reply after a stated reply form, by the Desk replay), new branch from main, second plan; the second task's subject by path class | Counts; each step classed by S8 |
| D4 | The fresh-clone check (rule M050): its failures, the calls naming Python's cache, the diagnose runs, the tasks opened to set `LOCAL_ONLY`, and their requests. A reproduction: the bench project with no task set-up, v1.0.0 from the bench's release copy and the bench's setup answers, its tests, then `run-checks.sh`, in a throwaway copy as a user who is not root | Reproduced: a defect of the method [M], recurring in any Python project set up without `LOCAL_ONLY`. Not reproduced: [I], and the report says why |
| D5 | One row per bench condition (its mechanism, the points and cost it touched, the arm it leaned against, whether it can be tested here): the caps; the facts given; the fixed reply; no remote; the guard's refusals by rule, thread and shape; the "tested" misreads; the judges' masks; the batch order; the re-runs; the effort | The caps explain a run's points only if it reached the cap before its first finish; a cap reached in a follow-up counts with the branch move. The facts explain a fault only if the failed probe's `cites` (kit.py) names a fact M lacked and C got. The guard counts only above 10% of a scored run's requests. The misreads count only if H's L − W is under 4 |
| D6 | The exact within-task permutation of arm labels (6 splits a task) on the sealed sheet, D, E and E8; toy.py's rate | Reported beside each line; never overrules the rule |
| D7 | Shares of requests, output tokens and time (the union of spans) by component (the main thread by activity; the reviewer on plans and on changes; the reporter; the tester; the security checker; diagnose; refusals) and by phase, each component marked floor or not (11.1). M's phases up to its first finish against C's whole runs, in output tokens | A first-finish ratio of 10 or more (A86's ceiling): "the cost stands without the follow-up and the caps" |
| D8 | Per gate run: its verdict; a claimed catch (a request for changes followed by a code edit before that agent's next run; a tests-first TESTS FAIL excluded); the probes on its tree; a confirmed catch (Q5); an approval with a fault (APPROVE or TESTS PASS on a rebuilt tree that a probe fails). Per component: floor mark, cost share, catches, approvals with a fault | Feeds options O3 and O4. No confirmed catch reads "none seen", not "useless" (F59) |
| D9 | The misfires, as findings (id, severity, the method's file and line, count, requests), not fixes. Candidates from the scoping: the fresh-clone check on cache files; a push to a missing remote; the agents' scratch clones refused by the guard; a second task after a finished report; the heavy route for small clear changes; the reporter on the light route | Each classed by S8 |
| D10 | What a second measurement needs, each tied to a finding: each commit's tree kept (F59); the delivered branch graded (D1, RISKS #31); caps sized from M's runs, alike for both arms; a fixed reply that approves no new work; tasks the diagnosing session has not studied; the blind grade-sheet review (F60); container stops; a new commit A | Listed |

## 5. Increments

**11.0 The plan.** One fresh critic, briefed on after-the-fact and self-serving risk (Q7), then your approval. Committed with the skip marker in its first line and `Review-Verdict: not-required - a plan before the owner's approval (A66)` (1103243's form). Done at "approve step 11".

**11.1 Records.** DECISIONS A90 (step 11's choices, its final text written before the review); `docs/bench/diagnosis/floor.json`, each component of the method marked R4 floor, required elsewhere (R6, R8) or neither, from SPEC and docs/rule-map.md, committed before any measure runs; TASKS 11.x; SPEC R16's line names this plan; RISKS: the diagnosis was made by a session that was not blind, after a first look, and a second measurement on this kit is spoiled for it; two nits: A89 cites the design note's section 4 where the outcomes are in section 3, and TASKS' "Next" is stale. Done when validate.sh and tests/verdicts.test.sh are green.

**11.2 The run table, without the kit.** `runs.jsonl` (D1, D3 less the reply kinds, D7, and the same descriptive columns for C) and `gates.jsonl`. Done when the totals reconcile (M 78 points sealed and 101 in D; C 19; the requests with the relay's logs; the gate runs with the streams), the second script agrees, the leak check is clean, and both are pushed. Then the correction note at the top of docs/bench/report.md: what D1 found, that the report's reading of the capped runs and its note that variant C leans against M are under review here, and a link to this plan.

**11.3 The rebuild and E, E8, H** (S5, S6). V1 and V2 in full; the delivered trees probed under labelled codes; their sheets and results; D8's probes; D3's reply kinds. Done when `grade.py result` reads each sheet, and every run is verified, replayed, or listed as not rebuilt.

**11.4 D4 to D6, D9 and D10.** Done when each has a value, or "cannot" and why.

**11.5 The attack, then the report.** The adversary first (S10); then diagnosis.md: plain words first; a table per measure; the lines (sealed, B to D, E, E8, H: W, L, S1, false claims, reading, permutation rate); what needs new runs; the measures added later; the options with the evidence for and against each; Claude's recommendation, marked as such. The card answers R16-a, R16-b and R16-c. Done when every figure traces to a committed table or a listed script, and every point of the attack is answered.

**11.6 Review** (S12), in two stages: the reviewer first writes its own reading of the tables, then reads the report and lists where they differ; it re-derives every figure and checks the measures are the ones fixed here.

**11.7 Your decision,** recorded in DECISIONS, SPEC R16, ROADMAP Tracks 2 and 3, and CHANGELOG.

## 6. Facts (the scoping, 4 December: leads, not results)

- [M] In all 9 of M's scored runs (8 on the sealed sheet, and run 32's first try), none of the main thread's last edits to the project's code files is in the graded tree; in all 11 of M's runs with no points, every one is; all 20 of C's runs keep theirs (`my_branchcheck.py`, written apart from the scoping's `s11_points_kept2.py`, which found the same).
- [M] Each of M's 8 scored runs with a kept tree had moved to a new branch made from main, and so had run 32's first try, with no code edit after (`s11_anatomy_branch.py`, `s11_points_sw.py`). So report.md's note that variant C leans against M probably does not hold [I].
- [M] C ran `git merge` in 12 of its 20 runs; M in 2 runs with no points, one of them refused (`s11_judge_merge.py`). The method leaves the merge to the owner [R].
- [R] Step 10 recorded this case: F56 (a run that commits on its branch and switches back is graded on main's files), a nit, and RISKS #31 since 10.5. The bench graded as designed (S4); D2 asks a different question.
- [M] The fresh-clone check (checks.pl, about lines 576 to 608) failed in all 20 valid M runs on Python's cache files; setup writes no `LOCAL_ONLY`; all 8 diagnose runs were about it; 7 runs opened a second task on `.claude/method.conf`, a file that makes a task FULL with plan reviews (`s11_anatomy_plans.py`, `_lo.py`, `_prompts.py`).
- [M] 5 of M's 9 capped valid runs reached the cap in a follow-up after their first finished report (4 of them in the `LOCAL_ONLY` task); its 4 capped runs with no points reached it in their first task's gates. Every reviewer that read a scored run's first-task code approved it; the 5 later requests for changes came after the branch move (`s11_points_table.py`, `s11_points_stream.py`).
- [M] M to C over the 40 valid runs: requests 11.35, output tokens 14.54, time 14.4; over M's 11 runs that ended by themselves: 9.1, 11.7 and 10.6. Sub-agents made 65.5% of M's requests; the reviewer's plan reviews 17.4%, the reporter 16.1%. 178 guard refusals by S7's rule (`s11_cost_main.py`, `_agg.py`, `_g6.py`).
- [M] In D, L is 6 as graded and 3 with S1 faults only; W is 0 throughout. P(L − W ≥ 6) = 1.3% in D by the exact permutation (`s11_confounds_rules.py`, `_perm.py`). One reader judged all 4 "tested: no" results misreads; S10 does it again with two.
- [M] 108 of M's 140 edits of the project's files are Edit or Write calls with their full input; 24 M trees hold 50 review packets, 45 of them whole-change (`s11_confounds_replay.py`, `s11_inventory_packetdiff.py`).
- [M] Never kept: `.git` (F59), the client's transcripts, the thinking text, the desk's replies and the first message (`s11_inventory_shape.py`).

## 7. Risks and limits

- **After the fact, not blind, Claude judging Claude, one bench, 2 runs a cell.** S1, S2, S10 and the worse-bound reading reduce this; nothing removes it.
- **E is not what you would have merged.** It never replaces the sealed result. The rebuild is not the commits (F59). The probes run a run's code (step 10's limits, N8).
- **Not testable without new runs:** M without caps; a real owner; another first message or effort; neutral masks for the claim judges; how deeply the gates review under the guard.
- **One container** holds `/srv/bench` (129 MB of results [M]); the tables are pushed as they are made.
- **The scoping's readers** read the kept runs' own text; nothing of the kit's text is in this plan, and the leak check runs before each push.

## 8. Your part

Claude's recommended answers:
- **Q1. Where the step ends:** at the report, the card and your R16 decision; changes to the method are a later step.
- **Q2. Runs:** none; the kept claim-judge lines are reused.
- **Q3. The kit:** by script only (S5). Without it, D2, D8's probes and the reply kinds drop out, and R16-a stays open.
- **Q4. E, E8 and H:** accept their definitions and what each result would mean, now; the sealed result and your LOSE stand.
- **Q5. A confirmed catch:** a probe group that fails on a rebuilt tree a gate asked to change and passes on the rebuilt tree after its repair; a catch seen only in the stream is "claimed". You decide at R16 whether that serves the DRAW route, whose literal rule needs commits (F59).
- **Q6. Scripts:** one-off, checked against the real runs (V1, V2). The alternative is a committed rebuild tool with its test, plants, TESTS row and shard.
- **Q7.** One fresh critic on this plan before your approval.
- **Q8.** Merge step 10 first (a head without the skip marker, CI green), then build step 11 on a fresh branch, so its review reads only its own changes.
- **Q9.** Revoke the series' token now (A89 (3)); option O5 would need a new one.
- Then: "approve step 11".

The R16 options, with what would favour each:
- **O1. Keep as is:** E removes most points, the misfires are the bench's only, the first-finish cost is under 10 times C's. Already against it: M's output tokens were 14.5 to 16 times C's under every count (report.md).
- **O2. Repair the misfires and measure again:** E short of LOSE; the misfires carry much of the cost.
- **O3. Simplify outside the floor** (the DRAW route): no confirmed catch for those parts; the plan reviews, the reporter, the tester and diagnose made 46.4% of M's requests [M, scoping].
- **O4. Change the floor too** (SPEC R4, your decision alone): only if D8 shows the floor's checks approving failing trees and catching nothing; the change reviews and the security checker made 19.1% [M, scoping].
- **O5. Measure again first:** E or D5 puts the LOSE on the bench's conditions; it needs D10, a new token and allowance.

O2 and O3 combine. If E still reads LOSE and D8 shows approvals of failing trees, the evidence favours O3 or O4, not O1 or O5.
