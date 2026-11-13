# C10-L01 The delivery problem DevOps answers: knowledge check answers

Try each question before reading its answer.

1. **b.** They are rewarded for opposing outcomes: development for change, operations for stability. (a), (c) and (d) are stereotypes, not mechanisms. The lesson's point is that the conflict comes from the incentive structure, so people behave rationally and still produce a poor result for the organisation.

2. **b.** A 40-change release has 40 suspects and may need 39 good changes rolled back to remove one bad one. Failures in a small release point directly at their cause. The other options are unrelated to batch size.

3. **The wall of confusion** is the boundary between development and operations (or any two silos) at which work is handed over by ticket and artifact. Any two of these are lost: context about what the change is meant to do and which settings it needs; knowledge of how production is configured and what has failed before; time (the ticket waits in a queue); the ability to fix problems quickly (the recipient lacks context and sends the work back). Accept equivalent answers.

4. First, thorough testing lowers the chance `p` that each change is faulty, but it does not change the shape of `1 - (1 - p)^n`: with 120 changes a small residual probability still adds up, and thorough testing of a big batch takes a long time, which lengthens lead time. Second, feedback arrives late: a defect found five weeks after the code was written is harder and more expensive to fix because the author has moved on and other changes depend on it. Third (bonus), when a big release does fail, diagnosis and rollback affect all the changes. The claim is incomplete, not necessarily wrong: testing is valuable but is not a substitute for small batches.

5. Probability of no faulty change = 0.99^30 = 0.7397. Probability of at least one = 1 - 0.7397 = 0.2603, which is **26.0 percent**.

6. Weekly value = 250 x 2.40 = 600. Over 7 weeks: 600 x 7 = **4,200** forgone. The assumption: the feature would earn the same value every week from the day it is released (no ramp-up, no seasonality), and the 250 extra orders are really caused by the feature. State this; the number is an estimate, not a measurement.

7. A CAB optimises for **preventing known bad changes from reaching production and for an audit trail**. DORA's research (reported in its annual reports and in the book *Accelerate*) found that heavyweight approval by an external body was associated with slower delivery and showed no evidence of lower change failure rates, while peer review and automated checks were associated with better outcomes. The certainty is limited: these are correlations in survey data from many organisations, so they are good grounds for a hypothesis in your own organisation, not proof.

8. Any three well-aimed questions, for example: What is our lead time and deployment frequency now compared with before? Who owns a change from code to production, and does that person wait on another team? Has the batch size or the number of hand-offs shrunk? Does the new team receive tickets from development, or does it provide self-service? Who is on call for failures, and do development and operations share the same goals? What practices (tests, small changes, automated deploys) is the tool actually used for?

9. Any two: operations skills (reliability, capacity, incident response, security) remain essential and are in more demand as systems grow; the responsibility is shared, not removed, so operations engineers work with development teams (SRE and platform teams are examples); someone must still run and be accountable for production; the research on DevOps measures how quickly and safely changes reach production, which needs operational knowledge.
