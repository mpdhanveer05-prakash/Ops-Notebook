# C10-L01 The delivery problem DevOps answers: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: finding the causes</summary>

Read the case slowly and underline each fact that explains a wait or a risk: "quarterly release", "120 changes", "weekend", "40-page document", "rollbacks", and the two managers' different measures. Each underlined fact is probably a cause. Then name the mechanism from the lesson: batch size, hand-off or queue, manual process, conflicting incentives, late feedback.
</details>

<details>
<summary>Hint 2: the probabilities</summary>

Use `1 - (1 - p)^n` with `p = 0.01`. For a release of 120 changes, `n = 120`. For a monthly release the case implies about a third of 120, which is 40. A weekly release of 10 changes is a rough quarter of the monthly batch. Round at the end to one decimal place of a percent. You can run the demonstration script with `P_FAIL = 0.01` and a list of batch sizes to check yourself.
</details>

<details>
<summary>Hint 3: the tool paragraph</summary>

Ask what the tool would automate. If the manager's plan still releases 120 changes once a quarter, a faster deployment of the same big batch does not reduce the batch risk, the waiting or the conflicting incentives. A deployment tool can be one useful part of a solution; it cannot be the whole solution. Avoid saying it will definitely fail or definitely work: you lack the evidence.
</details>

<details>
<summary>Hint 4: choosing three recommendations</summary>

Rank by the biggest wait or risk removed for the least cost. Ideas: release more often in smaller batches (starting with a monthly release); automate the build and the regression tests so that small releases cost little; give both heads a shared measure such as lead time and change failure rate; create a joint release review in place of throwing the document over the wall. For each, write one measure, for example "changes per release" or "hours of manual steps per release".
</details>

<details>
<summary>Hint 5: the myth</summary>

The proposal to buy a tool as the main response matches "DevOps is a set of tools". Explain why a pipeline tool does not change batch size, incentives or hand-offs by itself.
</details>
