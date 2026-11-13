# C16-L02 Service models and the shared-responsibility line: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: start from the model, then fill the columns</summary>

Decide the model for each component and option first (IaaS for anything on a VM, PaaS for a managed database, cache or queue, CaaS for containers). Then fill the four columns with the table in section 4.4 of the lesson in front of you.
</details>

<details>
<summary>Hint 2: what "shared" means</summary>

Use `shared` where the provider offers a mechanism but you still must configure or prove it: backups on a managed database, scaling of a managed database (you pick the size or add a replica), patching on a container platform where the nodes are the provider's but your image contents are yours.
</details>

<details>
<summary>Hint 3: the check keeps failing</summary>

Read the FAIL line: it names `component/option` and the rule. The usual ones are `secures_access` set to `provider`, an IaaS row with `scales=provider`, and a postgres row in option A or B with the wrong model. Make sure the file still has its header and no empty trailing columns.
</details>

<details>
<summary>Hint 4: structure of the recommendation</summary>

Paragraph 1: the option and why, tied to the owner's goals. Paragraph 2: three reasons, each citing a row such as `postgres/C`. Paragraph 3: main risk (lock-in, platform limits) and mitigation. Paragraph 4: who tests restores, load and building-loss drills, and when. Then the section "What does not change whichever option we pick".
</details>

<details>
<summary>Hint 5: reaching the word count</summary>

Under 200 words is usually missing the risk or the shared-item owners. Over 500 usually repeats the matrix; cite rows instead of describing them.
</details>
