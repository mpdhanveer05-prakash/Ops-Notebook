# C10-L04 Flow, feedback and continual learning: knowledge check answers

1. **b) 4 weeks.** Lead time = WIP / throughput = 20 / 5 = 4 weeks.

2. **b.** A WIP limit is a ceiling: when it is reached nobody pulls new work in, and people help finish what is already started. It is not a target to fill (a), a delivery promise (c) or a working-hours limit (d).

3. The Three Ways: **flow** (work moves quickly left to right; practices: small batches, WIP limits, automation of hand-offs), **feedback** (information moves quickly back right to left; practices: automated tests, monitoring, short review cycles), and **continual learning and experimentation** (practices: blameless reviews, retrospectives, game days, experiments). Accept other valid practices.

4. The developers should help clear the Testing column: review, pair with the tester, improve test automation or unblock something, rather than starting new items. Starting new work would add WIP, and by Little's law (lead time = WIP / throughput) more WIP behind a full constraint adds to lead time without raising throughput. Finishing existing work gives value sooner and exposes the real constraint (testing) so it can be improved.

5. Cost per week = T/k + 1 x 6 x k/2 = 300/k + 3k. The minimum is at k = sqrt(300 / 3) = **10 weeks**, with a cost of 300/10 + 3 x 10 = **60 per week**. If T falls to 3, k = sqrt(3 / 3) = **1 week** and the cost is 3/1 + 3 x 1 = 6 per week. A hundred-fold cut in release cost shortens the best interval by a factor of ten (and cuts the weekly cost tenfold). The model's numbers are illustrative; the point is that automation makes small batches economical.

6. Two ways, for example: (1) split the tests into a fast set that runs on every push (seconds to a few minutes) and a slow set that runs later in the pipeline; (2) run the integration tests on every pull request, in parallel, instead of after merge; (3) cache dependencies and run tests in parallel. What to measure: the time from push to first test result (median and 90th percentile); the number of times a change fails after merge; the age of the oldest open pull request. Any reasonable measure of loop time qualifies.

7. **Shift left** means moving quality, security and operability checks earlier, towards design and coding, where problems are cheaper to find (for example unit tests and dependency scans on every pull request). **Shift right** means observing and learning in production: monitoring, gradual release (canary, feature flags), fast rollback, because some information exists only with real traffic and data. A team needs both: left to catch most problems early and cheaply, right to catch what could only be seen in reality and to limit the effect.

8. Any three of: a clearly written scope and a way to stop the exercise immediately; backups and a tested recovery plan; a safe time and agreement from the people who could be affected; monitoring in place so the exercise can be observed; a named lead and a rollback; a blameless review planned afterwards. A first game day belongs in a **test or staging environment**, not production.

9. The four steps: understand the direction or challenge; grasp the current condition (with data); establish the next target condition; experiment towards it, one small experiment at a time, learning from each. Brewbase example target condition: "Within six weeks, the median lead time from commit to production for `orders-api` is under 14 days, down from 21, measured from pipeline and deployment records."

10. Commands (default 48 changes, seed 7):
    - `python3 sim.py --wip 3 --batch 1` gives a throughput of 0.626 changes per day and a lead time of 4.70 days.
    - `python3 sim.py --wip 24 --batch 1` gives a throughput of 0.630 and a lead time of 29.07 days.
    So `--wip 24` has the (very slightly) higher throughput, and `--wip 3` has a far lower lead time (4.70 against 29.07 days). By Little's law average WIP = throughput x lead time, so with nearly equal throughput a bigger WIP can only mean a longer lead time. The test stage is the bottleneck: at a WIP of 3 it is almost always busy, so more WIP adds only queue. Your exact output may differ in the last digit if you change the overhead or seed.
