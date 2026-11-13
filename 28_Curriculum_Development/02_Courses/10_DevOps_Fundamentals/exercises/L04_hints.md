# C10-L04 WIP limit simulation: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: which runs to choose</summary>

Use batch size 1 and try a spread of WIP limits such as 1, 2, 4, 8, 24 and 48. Then add two runs with bigger batches, for example `--wip 12 --batch 6` and `--wip 48 --batch 48`. A batch cannot be larger than the WIP limit.
</details>

<details>
<summary>Hint 2: recording the runs</summary>

Run `python3 ~/c10-lab04/sim.py --wip 4 --batch 1 --csv`. It prints one line: `wip,batch,throughput,lead_time`. Paste that line into `results.csv` under the header. Do not edit the numbers: the check compares them with the simulator. On Windows use `python` or `py` if `python3` is not found.
</details>

<details>
<summary>Hint 3: reading the table</summary>

Sort your batch-size-1 rows by WIP limit. Look at the throughput column: where does it stop rising? Look at lead time: does it ever stop rising? Then look at the stages: the simulator says test is the slowest stage on average (1.5 days of work per change against 1.0, 0.5 and 0.5 for the others).
</details>

<details>
<summary>Hint 4: using Little's law in your explanation</summary>

Write the law in words: average WIP = throughput x lead time. Say what happens to each term as you raise WIP past the point where throughput stops rising: throughput is flat, WIP grows, so lead time must grow. The simulator prints "throughput x lead time" and "average WIP" so you can show that the two agree for any run (`python3 sim.py --wip 8 --batch 1`).
</details>

<details>
<summary>Hint 5: the recommendation</summary>

Find the smallest WIP limit at batch size 1 whose throughput is within about one percent of the highest throughput you saw. Explain that anything above it only lengthens lead time. Quote two rows from your table.
</details>

<details>
<summary>Hint 6: the batch-size paragraph</summary>

Compare `--wip 48 --batch 1` with `--wip 48 --batch 48` (same WIP, different batch). Describe the change in throughput and lead time. The reasons: each change waits for the whole batch at every stage, and each batch pays the per-stage overhead.
</details>
