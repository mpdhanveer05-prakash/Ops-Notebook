# C10-L02 Map the Brewbase release value stream: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: getting the wait times</summary>

Each step has a `started` and a `finished` timestamp. The wait before step *n* is `started(n) - finished(n-1)`, in hours. Step 1 has no wait. Use a spreadsheet (subtract the two date-time cells and multiply by 24) or the stdlib `datetime` module. Lead time is `finished(11) - started(1)`, not the sum of the step durations.
</details>

<details>
<summary>Hint 2: process time</summary>

The column `hands_on_minutes` is the process time for each step. Add it up and divide by 60 to get hours. In this dataset `finished - started` of each step equals its hands-on time, so you can cross-check one against the other; in real data they often differ, and then the hands-on figure is the process time.
</details>

<details>
<summary>Hint 3: the checks that keep failing</summary>

If `lead_time_hours` fails, check you used elapsed hours and the right start and end rows. If `rolled_pca_percent` fails, multiply the eleven percentages as fractions (0.90 x 0.95 x ...) and then multiply by 100; do not average them. If the constraint check fails, name the step with the longest wait in front of it, and use its name or number in the file.
</details>

<details>
<summary>Hint 4: the two changes</summary>

Change A: the wait before step 8 becomes 24 hours instead of 120. Change B: the wait before step 6 becomes 8 hours and the process time of step 6 becomes 2 hours. The new lead time is the old one minus the hours you removed. Both together: subtract both. Check your arithmetic by recomputing from the edited table.
</details>

<details>
<summary>Hint 5: why change B lowers flow efficiency</summary>

Compute flow efficiency after change B: new process time over new lead time. Compare both the numerator and the denominator with the old values. Then state which one shrank by the larger share.
</details>

<details>
<summary>Hint 6: the summary for the owner</summary>

Three short paragraphs. First: where the time goes (use plain language: "of 532 hours, 486 were waiting"). Second: what to change first and what it will save. Third: what it will not fix (for example, that the quality of requests would still matter). Avoid the abbreviations %C/A and CAB without explaining them.
</details>
