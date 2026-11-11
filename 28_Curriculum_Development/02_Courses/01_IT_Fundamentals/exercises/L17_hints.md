# C01-L17 Practical assignment: hints

Open one hint at a time, and only after a real attempt at that part.

<details><summary>Hint 1: the shop kit list</summary>

Follow a till's order from the counter to the cloud on the map in section 5 and write down every box it passes through. Then add what the staff need that is not on that path (for example the barista screen and staff Wi-Fi), and how the shop reaches the rack. For each item ask "who gets called when this breaks?" and use the role table in section 4.11.
</details>

<details><summary>Hint 2: the rack check, space</summary>

Add the new host's rack units to what is already used and compare with the size of a half rack. Space is usually the easy part.
</details>

<details><summary>Hint 3: the rack check, power</summary>

Work out 80% of the power allocation first: that is your real limit, not the full allocation. Then add the new host's typical watts to the current load and compare. Express the result as a percentage of the allocation too. If it does not fit, say by how many watts.
</details>

<details><summary>Hint 4: options if it does not fit</summary>

Think about four directions: ask the provider for more (at a price), use less power for the same work, put the workload on equipment that already exists, or put it somewhere else entirely. For the "existing equipment" option, remember why Brewbase has **two** hosts (section 4.3): what must still be true if one of them fails?
</details>

<details><summary>Hint 5: colo or cloud for the loyalty service?</summary>

Look at the reasons in section 4.8. Is a loyalty-points service steady, or does its load follow customer orders (morning rush)? Where does the system it must talk to most (the ordering app) already run? What would each choice cost in hardware, power and skills? Then name one honest downside of whichever you choose: there is always one.
</details>

<details><summary>Hint 6: the four ITSM records</summary>

Use the two tie-breaker questions from the lesson's desk exercise: "Is the service broken for someone right now?" and "Is this a standard, pre-approved thing a user asked for?" For (d), notice the words "the same failure" and "the cause is not yet known".
</details>

<details><summary>Hint 7: the identity paragraph</summary>

Start with where the account is created (AD), how it reaches the cloud (synchronised to Entra ID), and what SSO gives the manager on day one. Then the last day: which single action removes access everywhere, and why does that only work if every application uses SSO? Use the words "joiner" and "leaver" for the two moments.
</details>
