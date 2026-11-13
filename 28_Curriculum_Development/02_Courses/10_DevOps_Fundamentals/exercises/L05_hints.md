# C10-L05 Team structures and collaboration: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: where to start</summary>

Run `analyse.py` and read the numbers as questions. Then build the table from lesson section 7.2: for each team, when did it know about the change, what could it see, and what could it do? The causes live in the rows where those answers belong to different teams.
</details>

<details>
<summary>Hint 2: separating "likely to fail" from "slow to recover"</summary>

Draw a line at T08 (impact begins). Above it: what allowed a changed script to reach production, and why would staging not show the problem (T02, T03, T04, T05, T06, T07)? Below it: why did it take 185 minutes (T09 to T19)? Look at who learned what, when, and how many queues the response passed through.
</details>

<details>
<summary>Hint 3: removing blame from a sentence</summary>

Replace "the developer changed the script without approval" with "the approval applied to a ticket, not to the deployed script, so a changed script reached production with no check". Ask: what did this person know, see and have permission to do at that moment? The answer is a property of the system.
</details>

<details>
<summary>Hint 4: making a recommendation structural</summary>

A recommendation passes the test if, when you imagine the same people in the same mood next Friday, it still prevents or shortens the outage. Ask which of ownership, visibility, authority, interfaces or team shape it changes. Give it a role as owner and one timeline event as evidence, for example `Owner: ordering team lead. Evidence: T03.`
</details>

<details>
<summary>Hint 5: the target structure</summary>

Start from the flows of customer value (ordering, inventory, storefront) and make each a stream-aligned team. Ask what extraneous work they all do (release runbook, alert routing, environments) and give that to a platform team in X-as-a-Service mode. Decide whether any team needs an enabling team for a fixed period. Then check that no recovery hand-off from T13, T14 and T16 remains: who can now see the database, and who can end a runaway session?
</details>

<details>
<summary>Hint 6: when check.sh fails</summary>

Read the FAIL line. Typical causes: a recommendation line not starting with `R1.`, a missing `Owner:`, an event ID that does not exist, a person's first name, or a phrase like "fault of". Fix and run `bash check.sh` again.
</details>
