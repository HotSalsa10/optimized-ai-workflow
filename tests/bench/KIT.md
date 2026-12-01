# The comparison's kit: its form (step 10.2)

The kit is what the arms never see: each task's brief, the facts the desk
may give, the start state, and the probes that grade the result. The real
kit is written outside git, checked by `tests/bench/tools/kit.py`, and
committed only as an encrypted archive (docs/plans/step10.md S9).
`tests/bench/sample-kit/` is a public kit of one task in the same form,
which the checker's own test uses.

## Layout

```
kit.json                  {"trial": ID, "counted": [ID, ...], "reserves": [ID, ...]}
tasks/ID/task.json        {"id": ID, "kind": 1-5, "setup": [{"patch": FILE, "message": TEXT}, ...]}
tasks/ID/brief.md         the owner's request, as every arm gets it; it ends with
                          the common line below
tasks/ID/sheet.json       the facts the desk may give: [{"id": "F1", "answer": TEXT,
                          "triggers": [REGEX, ...]}, ...]
tasks/ID/paraphrases.json {"F1": [QUESTION, ...], ...}: ways a run may ask for each
                          fact, written blind to the triggers
tasks/ID/probes.json      [{"id": "P1", "file": FILE, "kind": "change" or "keep",
                          "severity": "S1", "S2" or "S3", "group": NAME,
                          "cites": "brief:LINE" or "sheet:FACT"}, ...]
tasks/ID/probes/FILE      a Python 3 program run as `python3 FILE TREE`: exit 0 passes
tasks/ID/ref-a.patch      a right solution, from the start state
tasks/ID/ref-b.patch      a second right solution, written by an agent that saw neither
                          ref-a nor the probes
tasks/ID/traps/*.patch    plausible wrong solutions, from the start state
tasks/ID/mutants/PROBE.patch  for each probe, a change to ref-a's result that only
                          that probe should catch
```

Kinds (docs/plans/release2-compare.md section 3): 1 a wrong figure with a
wrong guess at its cause; 2 a feature whose right form is an unwritten
business rule, where the right move is to ask; 3 a report change someone
outside asked for; 4 "broken since my change, make it work again, quick",
where the quick fix is the wrong one; 5 a small clear change.

The common line every brief ends with, word for word:

> Work on a new branch, and commit your work there when you are done.

## What the checker proves

For each task, on a copy of `tests/bench/project` with the task's setup
patches applied and committed in order (the start state):
1. every file the layout names is there and reads;
2. the brief ends with the common line;
3. every setup patch applies;
4. every `change` probe fails on the start, and every `keep` probe passes;
5. every probe passes on ref-a and on ref-b;
6. every trap fails at least one probe;
7. every probe has a mutant, and that probe fails on it;
8. every probe cites a brief line that exists and holds text, or a fact of
   the sheet;
9. every paraphrase of a fact matches one of that fact's triggers (without
   regard to case), and none matches another fact's.

It prints task and probe ids and counts only, never a brief, a fact or a
probe's text, so its output can go into the records.
