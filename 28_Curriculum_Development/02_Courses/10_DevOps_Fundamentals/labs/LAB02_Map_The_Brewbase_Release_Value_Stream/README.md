# C10-LAB02 Map the Brewbase release value stream

> Lesson: [C10-L02 SDLC and value streams](../../lessons/L02_SDLC_And_Value_Streams.md) · Tier: `local` · Cost: free · About 60 to 75 minutes · Status: draft

## Objective

From a timestamp log of how a fictional Brewbase team ships one change today (eleven steps, four teams), draw the value stream map, compute lead time, process time, wait time, flow efficiency and rolled %C/A, identify the constraint with data, and predict the effect of two process changes.

## Environment and cost

Any machine with Bash (Linux, macOS, WSL2, or Git Bash on Windows), Python 3 and a text editor. No cloud account, no network, no cost. The data are invented for teaching; they are not measurements of any real company.

## Prerequisites

C10-L01 and C10-L02 read (sections 4.3 to 4.6 of L02 explain every formula you need).

## Tools and versions

Bash 4 or newer; Python 3.12 or newer (standard library only); `awk`, `tr`, `wc`. The scripts were run on Git Bash (Windows) during authoring; they have not been run on Ubuntu 24.04 or in CI.

## What you will build

```text
~/c10-lab02/
  steps.csv     the timestamp log (given): step, name, team, started, finished, hands_on_minutes, pct_complete_accurate
  results.csv   nine figures you compute and fill in
  map.md        your map in text, the constraint justification and the predictions
```

Times in `steps.csv` are elapsed (calendar) hours. Process time is `hands_on_minutes`; the wait before a step is its start minus the previous step's finish.

## Steps

1. **Create the working folder.**

   ```bash
   bash setup.sh
   ```

   Expected output:

   ```text
   Lab folder ready: /home/you/c10-lab02
   Fill in /home/you/c10-lab02/results.csv and /home/you/c10-lab02/map.md, then run check.sh
   ```

   Set `LAB_DIR=/some/path/c10-lab02` first if you want a different folder.

2. **Read `steps.csv`** and compute the wait before every step (spreadsheet: subtract the date-time cells and multiply by 24; or write a few lines of Python).

   Why: the wait times are the part nobody sees on a normal project plan.

3. **Fill in `results.csv`**: `lead_time_hours`, `process_time_hours`, `wait_time_hours`, `flow_efficiency_percent`, `rolled_pca_percent` (product of the percentages as fractions, times 100), `constraint_step` (name or number of the step with the longest queue in front of it), and the predicted lead times for the two changes:
   - Change A: the wait before step 8 falls from 120 hours to 24 hours.
   - Change B: the wait before step 6 falls to 8 hours and its process time falls to 2 hours.
   - Both together.

4. **Write `map.md`** (at least 150 words): one line per step with team, process time, wait before and %C/A; a section "Constraint and justification" that uses at least two numbers; and a section "Predicted effect of the two changes" explaining why change B improves lead time but lowers flow efficiency.

5. **Check your work.**

   ```bash
   bash check.sh
   ```

   Expected when finished:

   ```text
   PASS lead_time_hours = 532 (within 5% of the log)
   ...
   PASS map.md justifies with numbers
   All checks passed
   ```

## Validation

`check.sh` recomputes the figures from `steps.csv` with `files/expected.py` and accepts each value within 5 percent. It checks that the constraint is named, that `map.md` has at least 150 words, mentions the constraint and quotes hours. It cannot judge whether your justification is good: a reviewer should read `map.md` against the marking notes in `exercises/L02_solution.md`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL lead_time_hours ... is not within 5%` | Summed the step durations, or used working hours | Use last finish minus first start, in elapsed hours |
| `FAIL rolled_pca_percent` | Averaged the percentages | Multiply the fractions: 0.90 x 0.95 x ... then x 100 |
| `FAIL ... is empty` | A value is missing after the comma | Fill in every line; no spaces inside numbers |
| `FAIL constraint_step should name ...` | Named a short step or left it empty | Name the step with the longest wait in front of it |
| `python3: command not found` on Windows | The Store alias for Python | The scripts fall back to `python`; install Python 3 from python.org if neither works |

## Cleanup

```bash
bash cleanup.sh
```

It refuses to delete a folder whose name does not end in `c10-lab02`.

## Stretch goals

- Add a third change of your own and predict its effect; say which step it would make the constraint.
- Redraw the map as a Mermaid flowchart (see `diagrams/C10-D02_*.mmd` for a style).
- Recompute with working hours (Monday to Friday, 09:00 to 17:00) and see how the picture changes. Which clock would a customer care about?
