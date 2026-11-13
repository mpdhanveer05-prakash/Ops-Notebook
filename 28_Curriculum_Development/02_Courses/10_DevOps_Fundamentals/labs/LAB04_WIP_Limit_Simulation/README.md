# C10-LAB04 WIP limit simulation

> Lesson: [C10-L04 Flow, feedback and continual learning](../../lessons/L04_Flow_Feedback_And_Continual_Learning.md) · Tier: `local` · Cost: free · About 60 minutes · Status: draft

## Objective

Run a flow simulator with different WIP limits and batch sizes, record throughput and lead time, and explain the trend with Little's law and the bottleneck.

## Environment and cost

Any machine with Bash (Linux, macOS, WSL2, or Git Bash on Windows) and Python 3. No account, no network, no cost. No programming is needed: you run the script and read its output.

## Prerequisites

C10-L02 (Little's law) and C10-L04 sections 4.2 to 4.3 and 5.3.

## Tools and versions

Bash 4 or newer; Python 3.12 or newer (standard library only). The scripts were run on Git Bash (Windows) during authoring; they have not been run on Ubuntu 24.04 or in CI.

## What you will build

```text
~/c10-lab04/
  sim.py            the simulator (given)
  results.csv       wip,batch,throughput,lead_time   one line per run (at least six)
  explanation.md    your written explanation of the trend
```

**The model.** A team delivers 48 changes through four stages in order: develop, review, test, deploy. Each stage has one worker. Average work per change is 1.0, 0.5, 1.5 and 0.5 days, with seeded random variation. A batch of *B* changes moves through each stage together and pays a fixed 0.1 day of overhead per stage. The WIP limit is the maximum number of changes in progress. All changes wait in the backlog at day 0.

## Steps

1. **Create the working folder.**

   ```bash
   bash setup.sh
   ```

   ```text
   Lab folder ready: /home/you/c10-lab04
   Run:  python3 /home/you/c10-lab04/sim.py --wip 6 --batch 1   (use python if python3 is not found)
   Add one line per run to /home/you/c10-lab04/results.csv, write explanation.md, then run check.sh
   ```

2. **Run one simulation and read it.**

   ```bash
   python3 ~/c10-lab04/sim.py --wip 6 --batch 1
   ```

   ```text
   WIP limit 6 changes, batch size 1, 48 changes, seed 7
     all delivered after   76.2 days
     throughput            0.630 changes per day
     average lead time     9.05 days per change
     average WIP           5.70 changes
     throughput x lead time 5.70  (Little's law: equals average WIP)
   ```

   Why: the last two lines are equal for every run. That is Little's law at work.

3. **Collect at least six runs** with `--csv`, which prints `wip,batch,throughput,lead_time`:

   ```bash
   python3 ~/c10-lab04/sim.py --wip 4 --batch 1 --csv
   ```

   Use at least three different WIP limits with batch size 1 and at least two different batch sizes. Paste each line under the header of `results.csv` exactly as printed. A batch cannot exceed the WIP limit.

4. **Write `explanation.md`** (at least 120 words): how throughput changes with WIP and where it stops rising; how lead time changes; why (Little's law, and which stage is the bottleneck); and what happens with larger batches. Say which WIP limit you would choose and justify it with two rows from your table.

5. **Check your work.**

   ```bash
   bash check.sh
   ```

   Expected when finished: PASS lines for the runs, the match with the simulator and the explanation, then `All checks passed`.

## Validation

`check.sh` re-runs every row with `sim.py` and requires throughput and lead time within 2 percent of your recorded values; at least six distinct rows; at least three WIP limits at batch size 1; at least two batch sizes; an explanation of at least 120 words that mentions Little's law and the bottleneck (or constraint); and, if your own data show lead time rising with WIP, wording such as "longer", "higher" or "increase". It cannot judge the quality of your argument; compare it with `exercises/L04_solution.md`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `python3: command not found` | Python missing or only a Store alias on Windows | The scripts fall back to `python`; install Python 3 if neither works |
| `ValueError: need 1 <= batch <= wip` | The batch is larger than the WIP limit | Raise the WIP limit or lower the batch size |
| `FAIL row ... does not match the simulator` | A number was edited or rounded by hand | Paste the `--csv` line exactly as printed |
| `FAIL runs must differ in WIP limit or batch size` | Two rows share the same `wip,batch` | Change one of them |
| Header line missing | `results.csv` was overwritten | Add `wip,batch,throughput,lead_time` as the first line |

## Cleanup

```bash
bash cleanup.sh
```

It refuses to delete a folder whose name does not end in `c10-lab04`.

## Stretch goals

- Run `sim.py --overhead 0.5` and `--overhead 0.0`. How does the penalty for small batches change?
- Find the WIP limit at which throughput first reaches 99 percent of its maximum for your seed. Does a different `--seed` move it?
- Edit the `BASE` list at the top of `sim.py` so that review is the slowest stage. Predict first: where does the plateau move, and which stage is now the bottleneck?
