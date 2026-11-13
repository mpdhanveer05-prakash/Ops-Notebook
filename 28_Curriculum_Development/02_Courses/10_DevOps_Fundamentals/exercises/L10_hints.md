# C10-L10 Flow metrics, maturity and measurement pitfalls: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: read each definition as a claim</summary>

For each of the four metrics, ask three questions: what exactly is counted, where does the clock start and stop, and what is missing from the denominator or numerator? Write the answers beside the definition.
</details>

<details>
<summary>Hint 2: the deployment definition</summary>

Events with reason `Created` or `Started` happen whenever a pod is created or started: crash loops, autoscaling, node maintenance, rollouts of a configuration change. What single event means "a new version of the software was released to production"?
</details>

<details>
<summary>Hint 3: the lead time</summary>

"Pipeline start to the deployed event" starts after the commit, after review, after merge, even after any queue before the pipeline runs. Which part of the delay is that? Compare with the DORA definition of change lead time.
</details>

<details>
<summary>Hint 4: the change fail rate</summary>

Incidents "with caused_by set" requires someone to fill in a field. What other evidence of a failed change exists (hotfixes, rollbacks, reverts, an incident soon after a deployment)? And what is wrong with using the all-events count as the denominator?
</details>

<details>
<summary>Hint 5: the flow efficiency of 94 percent</summary>

Both the numerator and the denominator are the elapsed time between "in progress" and "done", differing only in the weekday rule, so the ratio is close to 100 percent by construction. What should the numerator be?
</details>

<details>
<summary>Hint 6: the plan</summary>

Pick at most four metrics. Pair at least one speed metric with one stability metric. For each, write the clock start, clock stop, source and owner. Finish with guardrails and a review date.
</details>
