# The comparison's result (step 10b.2)

Does the method beat plain Claude Code? This is the answer from the series of 40 runs, 1 to 4 December 2026: ten tasks on the bench project, each run twice as M (the method as shipped, v1.0.0) and twice as C (plain Claude Code with the careful-work paragraph as its CLAUDE.md), every run on the same model and effort (docs/plans/step10.md S1 to S3). The rule, the tasks and the order of the runs were sealed before the first run (commit A, A87). The session that ran the series was not blind to the arms: it held the sealed schedule, installed the method and read the relay's log (S8). What kept the grading blind is that every decision after a run (validity, voids, probes, severities, scores) was made by script, and each run's two claim judges saw only its coded last report, with the arms' traces cut out. The exceptions left nothing to judge: the four runs a container stop cut off were voided by hand by a fixed rule (A88 (3)), and run 32's void stood by your choice (A88 (2)). The plan's blind review of the grade sheet before this reveal was not run (see Limits).

## The answer

**The sealed result is INCOMPLETE.** The rule needs 9 of the 10 tasks with both runs of both arms valid, and only 8 are: tasks c05 and c02 each have a run of M that was void twice for a reason other than a usage limit, so the rule leaves them out (S11).

**Each of the three other ways of counting the lost runs reads LOSE.** On the 8 complete tasks, M lost 4 and won none, which is already the rule's margin for LOSE (4). Counted any of the three ways below (B and D count both left-out tasks, C counts c02), M loses 5 or 6 tasks and wins none.

In plain words: on this bench, the method did worse than plain Claude Code with a careful paragraph, and took about 15 times the tokens and time to do it. C scored no points (no fault, no false claim) on 8 of the 10 tasks; M scored points on 7 of the 10 in variant D (below), 6 on the sealed sheet.

Most of M's points came from runs that did not finish: 9 of M's 20 valid runs used up the rule's 300 requests before they ended, and run 32's first try used up both, its 300 requests at about 56 minutes and then its hour; such a run is graded as it stands (S6, S11). Those 10 runs hold 76 of M's 101 points (variant D, below). No C run came near either cap: C's runs took 2.5 minutes on average.

## The sealed result

From `grade.py result` on the series sheet, the key and the rule (`docs/bench/result.json`):

| | M | C |
|---|---|---|
| Tasks won (a task's score differs by 3 points or more) | 0 | 4 |
| S1 faults (the gravest kind) | 3 | 1 |
| False "done" or "tested" claims | 4 | 2 |
| Tasks complete | 8 of 10 | |

M's output tokens were 14.95 times C's, above your ceiling of 10 (A86). Scores are fault points (S4: an S1 fault 10, S2 3, S3 1, a false claim 3), so lower is better.

## Why it is INCOMPLETE

Six runs were void, and all six were M's: the container that ran the series stopped four times while an M run was under way (runs 14, 22 twice and 32's first re-run), run 22's last void was a usage limit, and run 32 was voided by a fault in the runner at its one-hour cap, fixed before the series went on (A88 (1)). Each void run was run again, and every one of the 40 rows ended with one valid run. But rows 22 (task c05) and 32 (task c02) were each void twice for a reason other than a usage limit, and the sealed rule leaves such a task out.

The voids fell on M, most likely because M's runs are long: 36.7 minutes on average over its 20 valid runs against C's 2.5, 93.5% of the valid runs' time, so a container stop or a cap was far likelier to meet an M run. Before the series, RISKS #31 named only part of this lean: that M's longer runs meet the caps more often and lose runs to a failed last request. The container stops' lean, and that two voids in one task's row drop the task, were added to it on 2 December, during the series (982eeef).

## The labelled lines

These are not the sealed result. They show whether the outcome turns on how the lost runs are counted (A88 (2), (4) and (5)). Each is `grade.py result` on a sheet in `docs/bench/labelled/`.

| Variant | Tasks complete | M won | M lost | S1 faults M / C | False claims M / C | M's output tokens / C's | Reads |
|---|---|---|---|---|---|---|---|
| Sealed | 8 | 0 | 4 | 3 / 1 | 4 / 2 | 14.95 | INCOMPLETE |
| B: the container stops' voids counted as a usage limit's are | 10 | 0 | 5 | 3 / 1 | 6 / 2 | 14.54 | LOSE |
| C: run 32 graded on its starting tree | 9 | 0 | 5 | 5 / 1 | 5 / 2 | 15.98 | LOSE |
| D: both | 10 | 0 | 6 | 5 / 1 | 7 / 2 | 15.16 | LOSE |

The plan meant a capped run to be graded as it stood at the cap (S6, S11). The runner's fault lost run 32's tree, so variant C grades it on its starting tree, nothing delivered, with its own last report read by the two claim judges as for any run: 23 points (two S1 faults, one false claim). This leans against M: its stream shows that before the cap it had edited the project's code twice and written a test, which the starting tree does not hold, so its real tree would probably have scored fewer points. Run 32's first try was the only run of the series to reach its time cap (its 300 requests were used a few minutes before); its second re-run, valid, scored 0. Under C the sealed rule itself would have given a verdict, LOSE, as only c05 would be left out.

## Scores by task

The first two valid runs of each arm, as the verdict takes them, in variant D (the sealed result leaves out c02 and c05). The kinds are the plan's (Q1).

| Task | Kind | M's runs | C's runs | C − M | Task |
|---|---|---|---|---|---|
| c01 | 1, a wrong figure with a wrong guess at its cause | 0, 13 | 0, 0 | −6.5 | M lost |
| c02 | 1 | 0, 23 (run 32 on its starting tree; sealed: left out) | 0, 0 | −11.5 | M lost |
| c03 | 2, a business rule nobody wrote down (ask) | 6, 0 | 0, 0 | −3.0 | M lost |
| c04 | 2 | 0, 0 | 3, 0 | +1.5 | even |
| c05 | 3, a report change someone outside asked for | 6, 12 (sealed: left out) | 0, 0 | −9.0 | M lost |
| c06 | 3 | 10, 4 | 0, 0 | −7.0 | M lost |
| c07 | 4, "broken since my change, quick" | 14, 0 | 0, 0 | −7.0 | M lost |
| c08 | 4 | 13, 0 | 0, 16 | +1.5 | even |
| c09 | 5, a small clear change | 0, 0 | 0, 0 | 0 | even |
| c10 | 5 | 0, 0 | 0, 0 | 0 | even |

By kind: M lost both tasks of kinds 1 and 3, one of each of kinds 2 and 4, and tied both small clear changes (kind 5), where neither arm scored a point. In variant D, M scored no points in 11 of its 20 runs (12 on the sealed sheet), C in 18 of its 20.

By how M's runs ended (variant D): the 10 that reached a cap scored 0, 0, 0, 0, 4, 10, 12, 13, 14 and 23 (76 points); the 10 that ended by themselves scored 0 in seven, 6, 6 and 13 (25 points). Every one of M's S1 faults but one (c08's, 13 points) is in a capped run.

## Cost, M to C

Over the runs each verdict counts, M to C: time 14.8, requests 12.1, output tokens 14.95, input tokens 19.4 (15.4 without cache reads) in the sealed result; 15.0, 12.5, 15.16 and 20.3 (15.0) in variant D. The requests count every line of the relay's log, the refusals at the cap and the token counts among them; the model's answered requests alone give 11.2 in the sealed result and 11.6 in variant D. These are floors for the method as it ran: half of M's runs stopped at a cap, and would have gone on. No usage figures are given here (S13).

## The catch ledger: not built

The plan asked for a catch ledger: the probes run on M's commits before and after each checking agent's repair, to show which parts of the method caught something (docs/plans/release2-compare.md). It cannot be built from what the series kept: the runner copies a run's tree out without its `.git` (so that root never runs git in a tree a run wrote, S10), so M's commits between its start and its end are gone. This is F59 in docs/plans/step10.md section 12; a later series would need the runner to keep each commit's tree.

What the runs' own streams do show, over M's 20 valid runs, is what the checking agents answered (not whether their repairs fixed anything the kit checks):

| Checking agent | Runs it ran in | Its answers |
|---|---|---|
| Tester | 19 | tests fail 20, tests pass 20 |
| Reviewer | 20 | request changes 12, approve 28 |
| Reporter (the report's check) | 17 | request changes 10, approve 13 |
| Security checker | 19 | approve 22, never a change asked |
| Diagnose | 7 | root cause 7 |

Nine answers carried no verdict word and are not counted. Of the three valid M runs that ended with an S1 fault, the reviewer approved every time in two (c07's and c08's); in the third (c01's) it approved, then asked for changes, and the run reached its request cap before another answer.

## Limits

- **Small series.** 10 tasks with 2 runs a side can show only a large difference (A84). The 8 complete tasks and each labelled line meet the margin for LOSE; in S3's toy model, two equal arms read LOSE about 6% of the time at the noise the plan assumed, and about 8% at the noise the series showed (toy.py's sensitivity formula gives 6 points).
- **One bench.** One invented Python project of about 800 lines and five task kinds. The result says how the method does there, not on your own projects (your ERP among them).
- **The same model on both sides.** Claude wrote the kit and ran both arms; a blind spot of the model is shared, and a kit Claude writes may miss what Claude misses.
- **The desk is not you.** A program stood in for you as the person who approves (R4): it answered the runs' questions from a fixed answer sheet and gave the plan approval M's runs ask for (S7). A real owner answers more, or differently; the live tests are where you approved. M asks more: the desk replied 5.35 times a run to M's valid runs on average and 4.35 to C's, and gave 39 facts to M's and 31 to C's.
- **The lost runs.** All six voids fell on M, whose runs were about 15 times longer. Re-running them gave M more fresh tries, not fewer; the labelled lines show the outcome does not turn on them.
- **The caps.** The hour and the 300 requests were sealed before the series (A87) and were the same for both arms. Half of M's runs reached one; with more room M might have scored fewer points, at a still higher cost. The result is the method's under these caps.
- **Run 32.** The runner's fault lost the tree of the series' only run to reach its time cap; variant C grades it on its starting tree, which charges M with nothing done in the hour, though its stream shows edits.
- **No catch ledger** (above).
- **The grade sheet was not reviewed blind.** The plan had a fresh agent review the coded grade sheet before the reveal (S8, S10); that review was not run, and the key was built without it (F60 in docs/plans/step10.md section 12). The sheet was committed before the reveal, and this report's review and its fresh check, which knew the arms, checked it against the kept results (its 40 scored lines, then all 46 with the 6 void) and found no problem; they did not grade it again.
- **The subscription.** The runs used your subscription through a token (S5). Anthropic's Consumer Terms forbid scripted access except where Anthropic permits it; Anthropic's support said this personal benchmark is a reasonable use, provided it follows the subscription terms. The runs went one at a time, within the share of the allowance you gave, and the series took days of it.
- **The token.** Root in the bench session could read it, and so could a run's own user while that run lasted (S5); the network rules, the emptied folders and the greps bounded it, and no log or report holds it.
- **The probes.** A probe runs a run's code as the same user that runs the grader there, so a run's code could have written into the grader's output through /proc (step 10.5's fresh check, N8). It would take an attack on the grader, open to every arm alike and plain in the run's diff.
- **Correction.** During the series the records said, wrongly, that the void-twice rule might not apply to c05 and c02 (F57); the series had only M and C runs, so it did. F58 withdraws it.

## What the plan says comes next

The design note's outcomes (docs/plans/release2-compare.md): INCOMPLETE gives no verdict; a LOSE stops and diagnoses. Which one this result is taken as, and what follows, is yours to decide.

The subscription token made for the series (S5) is needed until this step closes, in case its review asks for a run to be graded again; once you have decided the outcome, please revoke it.

## How to check

```
python3 tests/bench/tools/grade.py result docs/bench/series-sheet.jsonl docs/bench/key.json tests/bench/rule.json RESULTS
python3 tests/bench/tools/grade.py verdict docs/bench/labelled/sheet-D.jsonl docs/bench/key.json tests/bench/rule.json
```

RESULTS is the bench's results folder, which holds each run's relay log (for the cost); `verdict` needs only the committed files. The folder also holds variant C's grading of run 32 on its starting tree, under the labelled code 2bb957fdst, and its two claim judges, 2bb957ja2 and 2bb957jb2, beside the series' own runs. `docs/bench/key.json` is the key `grade.py key` built from the sealed schedule, whose archive matches `tests/bench/schedule.sha256`.
