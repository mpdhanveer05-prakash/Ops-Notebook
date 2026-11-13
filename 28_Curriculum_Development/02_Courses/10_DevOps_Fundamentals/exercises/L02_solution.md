# C10-L02 Map the Brewbase release value stream: reference solution and marking notes

`labs/LAB02_Map_The_Brewbase_Release_Value_Stream/solution.sh` writes this solution automatically. Figures computed from `steps.csv`:

| Measure | Value |
|---|---|
| Lead time | 532 hours (from 2026-03-02 09:00 to 2026-03-24 13:00) |
| Process time | 46 hours |
| Wait time | 486 hours (532 - 46) |
| Flow efficiency | 46 / 532 = 8.65 percent |
| Rolled %C/A | 0.90 x 0.95 x 0.85 x 0.90 x 0.95 x 0.80 x 0.90 x 0.95 x 0.98 x 0.85 x 1.00 = 35.4 percent |
| Constraint | Change advisory board approval (step 8): 120 hours of wait in front of one hour of work |
| Change A (approval wait 120 h to 24 h) | lead time 436 hours, flow efficiency 46 / 436 = 10.6 percent |
| Change B (regression wait 90 h to 8 h, process 12 h to 2 h) | lead time 440 hours, process time 36 hours, flow efficiency 36 / 440 = 8.2 percent |
| A and B together | lead time 344 hours, process time 36 hours, flow efficiency 36 / 344 = 10.5 percent |

## Per-step waits

Step 1: 0 h. Step 2: 70 h. Step 3: 48 h. Step 4: 20 h. Step 5: 30 h. Step 6: 90 h. Step 7: 24 h. Step 8: 120 h. Step 9: 48 h. Step 10: 24 h. Step 11: 12 h. The sum is 486 hours.

## Constraint justification (model answer)

The approval board has the longest queue in the stream: 120 hours of waiting in front of one hour of work, ahead of manual regression testing (90 hours) and the weekly prioritisation meeting (70 hours). Because the board meets weekly, every change must queue for it however fast development was. Of 532 hours of lead time, 486 are waiting, so even a perfectly fast deployment cannot change the customer's wait much. This is a diagnosis from the data: whether the board is *short of capacity* or merely scheduled weekly is a question to ask the people involved before changing it.

## Why change B lowers flow efficiency (model answer)

Change B removes 82 hours of waiting and 10 hours of process time. Lead time falls from 532 to 440 hours, an improvement of 17 percent. The process time (the numerator of flow efficiency) falls from 46 to 36 hours, a drop of about 22 percent, which is a larger proportion than the fall in lead time (the denominator). So the ratio gets smaller: 8.2 percent against 8.65 percent. Customers get their change 92 hours sooner, so lead time is the better headline measure.

## Owner summary (model answer, about 190 words)

"The feature took five weeks mostly because it was waiting, not because anyone was slow. Of the 532 hours (about 22 days) between the request and customers getting it, only 46 hours were people working on it. The rest, 486 hours, was waiting: for the weekly priority meeting, for the test team, and above all for the weekly approval board, which has the longest queue of 120 hours for a one-hour decision.

The first thing to change is the approval step. If ordinary, low-risk changes could be approved in a day instead of a week, the whole process would be about 96 hours faster. The second is the manual regression testing: automating it and starting it sooner would save roughly another 90 hours. Together these two would cut the time to about 344 hours, a third less.

What this will not fix: about one in three changes still has to go back somewhere because a request or a hand-off was incomplete. Clearer requests and a shared definition of 'ready' would be the next thing to look at."

Check: 344 / 532 = 0.647, so a reduction of about 35 percent ("about a third").

## Marking notes

| Criterion | Points |
|---|---|
| All six measures within 5 percent (check.sh) | 6 |
| 11 steps listed with team, process, wait and %C/A in map.md | 2 |
| Constraint named and justified with at least two numbers | 2 |
| Predictions for A, B and both within 5 percent | 3 |
| Explanation of why B lowers flow efficiency (numerator shrinks proportionally more) | 2 |
| Owner summary: where time goes, what first, what it will not fix, no jargon | 3 |

18 points; 13 or more passes. Common weaknesses: summing step durations instead of using the start and end timestamps; treating the slowest *step* as the constraint instead of the longest *queue*; claiming that change B improves flow efficiency.
