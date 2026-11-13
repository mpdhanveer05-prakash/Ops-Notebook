# C10-L04 WIP limit simulation: reference solution and marking notes

`labs/LAB04_WIP_Limit_Simulation/solution.sh` produces a reference `results.csv` and `explanation.md`. These figures were produced by running `sim.py` with its defaults (48 changes, overhead 0.1 day, seed 7) during authoring:

| WIP limit | Batch | Throughput (changes/day) | Average lead time (days) |
|---|---|---|---|
| 1 | 1 | 0.265 | 3.78 |
| 2 | 1 | 0.502 | 3.96 |
| 3 | 1 | 0.626 | 4.70 |
| 4 | 1 | 0.630 | 6.16 |
| 6 | 1 | 0.630 | 9.05 |
| 8 | 1 | 0.630 | 11.78 |
| 12 | 1 | 0.630 | 16.83 |
| 24 | 1 | 0.630 | 29.07 |
| 48 | 1 | 0.630 | 39.61 |
| 6 | 2 | 0.632 | 9.11 |
| 8 | 4 | 0.541 | 14.28 |
| 12 | 6 | 0.506 | 22.47 |
| 24 | 12 | 0.477 | 44.99 |
| 48 | 48 | 0.295 | 162.66 |

## What the table shows

- **Throughput saturates at about 0.63 changes per day** once the WIP limit reaches 4. The test stage needs on average 1.5 days of work plus 0.1 day of overhead per change, so it can finish at most about 1 / 1.6 = 0.625 changes per day; the measured plateau of 0.630 agrees within the variation of the seeded random times. Test is the bottleneck.
- **Below the saturation point** (WIP 1 to 3) throughput is lower because the stages wait for each other. A WIP limit of 1 gives 0.265 changes per day.
- **Above it**, lead time grows roughly in proportion to WIP: 6.16 days at a limit of 4 and 39.61 days at a limit of 48, for the same throughput. That is Little's law: average WIP = throughput x lead time, and throughput is flat.
- **A recommendation** for batch size 1: a WIP limit of 4 (throughput 0.630, lead time 6.16 days). WIP 3 gives 0.626 and 4.70 days: a defensible choice if shorter lead time matters more than the last 0.6 percent of throughput. Anything above 4 only lengthens lead time.
- **Larger batches hurt:** at a WIP of 48, a single batch of 48 gives a throughput of 0.295 and a lead time of 162.66 days, against 0.630 and 39.61 days with batches of one.

## Model answer for the explanation (about 230 words)

See `explanation.md` as written by `solution.sh`. A satisfactory explanation: states Little's law, identifies test as the bottleneck, says throughput stops rising beyond a WIP of about 4 while lead time keeps increasing, recommends a limit with two rows of evidence and explains the batch-size result.

## Real-world practice paragraph (example)

"For Brewbase, limit pull requests to about 200 changed lines and ask reviewers to respond within four working hours. A smaller change means a smaller batch (less to diagnose) and faster review feedback. I would measure median time from pull request opened to merged, and the median size of merged pull requests."

## Marking notes

| Criterion | Points |
|---|---|
| At least six distinct runs; variety of WIP limits and batch sizes (check.sh) | 3 |
| Every row matches the simulator (check.sh) | 3 |
| Explanation uses Little's law correctly | 3 |
| Bottleneck named and linked to the throughput plateau | 2 |
| Recommendation with two rows of evidence | 2 |
| Batch-size paragraph explains why the whole-backlog batch is the worst case | 2 |
| Real-world practice proposed with a measure | 1 |

16 points; 12 or more passes. Common weaknesses: claiming that a higher WIP limit always increases throughput; ignoring the fall in throughput at a WIP limit of 1 or 2; explaining the lead-time rise as "people work slower".

## Limits of the simulation

The simulator is a simplified model: one worker per stage, a fixed overhead per batch and per stage, seeded random task times and no interruptions, rework or priorities. The shape of the results (a throughput plateau, lead time growing with WIP, larger batches hurting) is the general lesson; the specific numbers belong only to this model.
