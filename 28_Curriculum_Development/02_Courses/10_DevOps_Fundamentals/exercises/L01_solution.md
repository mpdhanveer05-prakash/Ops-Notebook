# C10-L01 The delivery problem DevOps answers: reference solution and marking notes

One good answer, not the only one. Accept any diagnosis that follows the rubric at the end.

## Diagnosis of Harbor Books (reference, about 520 words)

**Causes of slow or risky delivery.**

1. **Large batches (batch size).** A release contains around 120 changes and happens quarterly. Risk accumulates across all of them and every failure has 120 suspects.
2. **Late feedback.** A feature written in two weeks waits for the quarterly release, so a developer may learn about a defect up to three months later, when the code is cold.
3. **Manual, rarely practised deployment (manual process, vicious circle).** A weekend deployment from a 40-page document is slow, error-prone and rarely rehearsed, which discourages releasing more often. Three of the last three releases needing a rollback is consistent with that.
4. **Conflicting incentives (conflicting incentives and hand-offs).** The head of Development is measured on features delivered and the head of Operations on uptime. Neither measure rewards getting changes safely to customers, so each side protects its own number.
5. Also acceptable: the hand-off of the document from development to operations (lost context) and the weekend work causing tired people to make mistakes.

**Probabilities** (assumption: each change independently has a 1 percent chance of containing a defect; this is a teaching assumption, not a measurement of Harbor Books):

| Release size | Probability of at least one defect |
|---|---|
| 120 changes (quarterly) | 1 - 0.99^120 = 70.1% |
| 40 changes (monthly) | 1 - 0.99^40 = 33.1% |
| 10 changes (weekly) | 1 - 0.99^10 = 9.6% |

The risk per release falls sharply with smaller batches, and when something does break there are far fewer suspects.

**The £150,000 tool.** On its own the tool is unlikely to fix the problem. It may help with cause 3 if it automates the deployment steps, but it would still deploy a 120-change batch once a quarter, so the batch risk, the late feedback and the conflicting incentives would stay. Whether it is worth buying depends on how it is used; we do not have enough evidence to say it would fail or succeed. What is also needed: smaller batches, automated tests, shared measures between the two departments and a joint review of each release.

**Recommendations, in priority order.**

1. Move from quarterly to monthly releases, then fortnightly, by shrinking batches. *Measure:* changes per release and weeks between releases.
2. Automate the build, the regression tests and the deployment steps so a release no longer needs a weekend and a 40-page document. *Measure:* hours of manual work per release and the rollback rate.
3. Give both heads one shared measure (lead time from commit to production, and change failure rate) and hold a joint review after each release. *Measure:* the two figures reported monthly, and the review actually held.

**Myth.** "DevOps is a set of tools." The proposal treats the purchase as the transformation. Tools automate practices; here the practices (small batches, shared goals) are missing.

## Marking notes

| Criterion | Points |
|---|---|
| At least four distinct causes, each with a named mechanism | 4 |
| Three probabilities correct to one decimal place (70.1, 33.1, 9.6), assumption stated | 3 |
| Tool paragraph: does not claim certainty; explains what remains unfixed | 2 |
| Three recommendations in priority order, each with a measure | 3 |
| Myth identified correctly and explained | 2 |
| Length 400 to 700 words and clear writing | 1 |

15 points available; 11 or more passes. Common weaknesses: recommending "adopt DevOps" without a concrete change; giving probabilities without stating the assumption; claiming the tool will "definitely" or "never" work.
