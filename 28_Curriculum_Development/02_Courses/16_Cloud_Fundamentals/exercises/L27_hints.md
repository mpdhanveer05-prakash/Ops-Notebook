# C16-L27 Choosing a provider and the Brewbase capstone design: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: weights come from the person, scores come from evidence</summary>

Decide the weights first, from what each person told you: Asha wants openings, so job demand and ecosystem weigh heavily; Ravi's employer already pays for Microsoft licences, so existing licences and skills weigh most; Meera works with Kubernetes and Google's data products, so licences and skills (her existing skills) and ecosystem weigh most. Only then score the providers. Scores are not facts; write a short evidence note for each and say where you looked, with the date.
</details>

<details>
<summary>Hint 2: the script</summary>

Store the weights as a list in the same order as the criteria and each provider's scores as a list in the same order. The weighted total is the sum of weight times score. Print the totals and name the highest. Check for ties; if two providers tie, say so and use the "what would change my mind" criterion to break it.
</details>

<details>
<summary>Hint 3: the decision record</summary>

Five parts: context (who, goal, constraint), decision (one sentence), consequences (good and bad), rejected alternatives (with a reason each), and what would change my mind (a condition you can test, for example "if the employer migrates its identity to another provider" or "if the roles I apply for ask mainly for another cloud").
</details>

<details>
<summary>Hint 4: the mapping rows</summary>

Choose five rows of your `provider_mapping.csv`. For each, open the provider's current documentation page for the service, find one difference in limits, defaults or features (for example how subnets relate to zones, or how long a retention can be), and record the page title and the date you read it. If you cannot check a row, write "not checked" and why. Never invent a limit.
</details>

<details>
<summary>Hint 5: stale facts</summary>

Think of facts that change: region lists, free-tier terms, discount names, service names, price levels, job-market shares. Pick the one your answer depends on most and say how you would re-check it.
</details>

<details>
<summary>Hint 6: self-review checklist</summary>

Does the script run? Do the totals in the document match its output? Do the three people have different weights? Does the record say what would change your mind? Do five rows have a source and date or an honest "not checked"? Is there one named stale-fact risk?
</details>
