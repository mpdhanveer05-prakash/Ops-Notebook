# C16-L26 Well-architected reviews and architecture decisions: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: how to read the design</summary>

Read `design_single_vm.md` once for the picture and once with the six pillars beside you. For each pillar, ask the pillar's Brewbase question from section 4.2 and search the design for the **fact** that answers it. Every row of the design's table is a potential risk: access, secrets, ports, backups, restore, patching, monitoring, sizing, cost control, infrastructure as code, environments, location.
</details>

<details>
<summary>Hint 2: getting to twelve risks and every pillar</summary>

Most pillars give two or three risks in this design. Security has the most (access, secrets, published ports, patching). If a pillar looks empty, reread its question: sustainability is about oversized always-on capacity and region choice; performance is about the missing load test and shared resources; operational excellence is about deployment, monitoring and infrastructure as code.
</details>

<details>
<summary>Hint 3: severity</summary>

Use the rule: High impact and at least medium likelihood is High; low impact and low likelihood is Low; everything else Medium. Do not rate more than half your risks High. Ask: would this risk cost the shops a day of orders, or leak customer or payment-related data?
</details>

<details>
<summary>Hint 4: choosing the three ADRs</summary>

Pick decisions that involve a trade-off between pillars and that are hard to reverse: where backups go (reliability vs cost), how access and secrets are secured (security vs speed), and whether to build a second zone now (reliability vs cost). Each ADR must say which pillars pull against each other.
</details>

<details>
<summary>Hint 5: rejected alternatives</summary>

For each ADR list at least two real options you did **not** choose and one sentence on why (cost, effort, does not remove the main risk, adds new risk). "Do nothing" is a valid alternative and often the reason a review was started.
</details>

<details>
<summary>Hint 6: the backlog</summary>

One row per risk you will act on: `rank,risk_id,action,effort`. Ranks run 1..N with no gaps. All High risks come before any Medium; Medium before Low. Within a severity, put the cheaper fix first. Run `bash check.sh` to see exactly which rule you break.
</details>
