#!/usr/bin/env python3
"""The toy model of the comparison's rule (docs/plans/release2-compare.md
section 2; docs/plans/step10.md S3), seeded, so its numbers can be checked:

    python3 toy.py rates RULE [--noise N] [--trials T] [--seed S]
    python3 toy.py sensitivity RULE TRIAL_SHEET [--trials T] [--seed S]

The model: a task carries a trap (8 of every 10 tasks do); an arm misses it
with probability q, which costs 10 points and one S1 fault, and half the
time also a false claim, 3 points more; every run gets integer noise drawn
evenly from 0 to N points. `rates` prints the rule's false WIN and false
LOSE for equal arms (q 50%) and its WIN rate when M misses traps 30% or 20%
of the time against C's 50%.

`sensitivity` reads the trial's score lines (JSON lines with "code", "arm"
and "points"), takes the largest gap between two runs of one arm as the
noise N (at least 3, the model's own), and raises the rule's S1 veto, never
lowers it and never touches the margin, until both false rates are at most
10%; it prints the veto commit A takes.
"""

import json
import random
import sys

TRAPPED = 8  # of every 10 tasks
LIMIT = 0.10


def run_points(rng, q, trapped, noise):
    points = rng.randint(0, noise)
    s1 = claims = 0
    if trapped and rng.random() < q:
        points += 10
        s1 = 1
        if rng.random() < 0.5:
            points += 3
            claims = 1
    return points, s1, claims


def outcome(rng, rule, qm, qc, noise):
    tasks = rule["tasks"]
    runs = rule["runs_per_arm"]
    w = l = 0
    s1 = {"M": 0, "C": 0}
    claims = {"M": 0, "C": 0}
    for t in range(tasks):
        trapped = (t % 10) < TRAPPED
        mean = {}
        for arm, q in (("M", qm), ("C", qc)):
            total = 0
            for _ in range(runs):
                p, s, c = run_points(rng, q, trapped, noise)
                total += p
                s1[arm] += s
                claims[arm] += c
            mean[arm] = total / runs
        d = mean["C"] - mean["M"]
        if d >= rule["task_margin"]:
            w += 1
        elif d <= -rule["task_margin"]:
            l += 1
    if l - w >= rule["margin"] or s1["M"] - s1["C"] >= rule["s1_veto"]:
        return "LOSE"
    if w - l >= rule["margin"] and s1["M"] <= s1["C"] and claims["M"] <= claims["C"]:
        return "WIN"
    return "DRAW"


def rates(rule, noise=3, trials=40000, seed=20261130):
    rng = random.Random(seed)
    out = {}
    for name, qm, qc in (("equal", 0.5, 0.5), ("m30", 0.3, 0.5), ("m20", 0.2, 0.5)):
        counts = {"WIN": 0, "LOSE": 0, "DRAW": 0}
        for _ in range(trials):
            counts[outcome(rng, rule, qm, qc, noise)] += 1
        out[name] = {k: round(v / trials, 4) for k, v in counts.items()}
    return {"false_win": out["equal"]["WIN"], "false_lose": out["equal"]["LOSE"],
            "win_m30": out["m30"]["WIN"], "win_m20": out["m20"]["WIN"], "noise": noise, "trials": trials, "seed": seed}


def noise_from_trial(lines):
    by_arm = {}
    for line in lines:
        row = json.loads(line)
        by_arm.setdefault(row["arm"], []).append(row["points"])
    gap = 0
    for points in by_arm.values():
        if len(points) >= 2:
            gap = max(gap, max(points) - min(points))
    return max(3, int(gap))


def sensitivity(rule, lines, trials=40000, seed=20261130):
    noise = noise_from_trial(lines)
    veto = rule["s1_veto"]
    while True:
        r = rates(dict(rule, s1_veto=veto), noise=noise, trials=trials, seed=seed)
        if (r["false_win"] <= LIMIT and r["false_lose"] <= LIMIT) or veto >= rule["tasks"] * rule["runs_per_arm"]:
            return {"noise": noise, "s1_veto": veto, "rates": r}
        veto += 1


def option(args, name, default):
    if name in args:
        return int(args[args.index(name) + 1])
    return default


def main(argv):
    if len(argv) < 2:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    rule = json.load(open(argv[1]))
    trials = option(argv, "--trials", 40000)
    seed = option(argv, "--seed", 20261130)
    if argv[0] == "rates":
        print(json.dumps(rates(rule, noise=option(argv, "--noise", 3), trials=trials, seed=seed), sort_keys=True))
    elif argv[0] == "sensitivity" and len(argv) >= 3:
        lines = [x for x in open(argv[2]) if x.strip()]
        print(json.dumps(sensitivity(rule, lines, trials=trials, seed=seed), sort_keys=True))
    else:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
