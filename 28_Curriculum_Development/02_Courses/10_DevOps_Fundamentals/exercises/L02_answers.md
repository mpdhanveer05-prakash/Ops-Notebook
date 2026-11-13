# C10-L02 SDLC and value streams: knowledge check answers

1. **b) 5%.** Flow efficiency = process time / lead time = 6 / 120 = 0.05 = 5 percent. For 114 of the 120 hours nothing is being done to the change.

2. **b.** %C/A is the share of incoming work that the step can use without going back for corrections or missing information. (a) describes flow efficiency, (c) test pass rate and (d) budget are unrelated.

3. Process time is the time people are actually working on the item; wait time is the time it sits untouched between steps. The item is always in exactly one of the two states (being worked on, or waiting), so the elapsed time through the stream is the sum of the time in each state: lead time = process time + wait time. Credit also noting that the totals can be checked against each other as a sanity test.

4. Rolled %C/A = 0.95 x 0.90 x 0.85 x 1.00 = 0.72675, about **72.7 percent**. In plain words: only about 73 items in 100 travel through all four steps without any step having to send something back for correction or clarification; about 27 in 100 need at least one hand-back.

5. Lead time = WIP / throughput = 18 / 6 = **3 weeks**. Halving WIP to 9 at the same throughput gives 9 / 6 = **1.5 weeks**. The caveat: the throughput must really stay at 6 per week, which is true only if the constraint is kept busy. If the WIP limit is too low and starves the constraint, throughput falls.

6. The proposal targets the wrong place. Deployment totals 28 hours (4 of work plus 24 of waiting) and automation could at best remove about 4 hours of work plus part of the wait. The CAB approval has 120 hours of wait in front of one hour of work: it is the longest queue and likely the constraint, because every change must pass through a weekly meeting. Better first moves: make the approval faster (for example, pre-approved standard changes for low-risk work, or an on-demand approval) or replace it with automated, recorded checks. Automating deployment may still be worthwhile later, once the constraint has moved. Credit answers that state the numbers and that the conclusion depends on the data.

7. New lead time = 532 - (90 - 8) - (12 - 2) = 532 - 82 - 10 = **440 hours**. New process time = 46 - 10 = 36 hours. New flow efficiency = 36 / 440 = **8.2 percent**, down from 8.65 percent (46 / 532). The efficiency falls because the change removed more *process time* (10 hours of the numerator) in proportion than it removed total time: it shrank both the numerator and the denominator, and the numerator by a bigger share. Lead time, which is what customers feel, improved by 92 hours. This is why lead time is the headline measure.

8. The five steps: identify the constraint; exploit it (keep it busy on valuable work); subordinate the other steps to it; elevate it (raise its capacity); repeat, because the constraint moves. Improving a non-constraint step does not raise the output of the system because the output rate is limited by the constraint: a faster step upstream only builds a bigger queue in front of the constraint, and a faster step downstream just waits more often.

9. New lead time: the stream now ends at 2026-05-06 13:00. From 2026-05-04 09:00 that is 2 days plus 4 hours = **52 hours**. Process time is unchanged at 6.25 hours. Flow efficiency = 6.25 / 52 = **12.0 percent**. The wait before the last step becomes 2.25 hours (from 09:45 to 12:00), so the waits sum to 24.5 + 19 + 2.25 = 45.75, and 52 - 6.25 = 45.75, which confirms the figures. Running the script prints these values.
