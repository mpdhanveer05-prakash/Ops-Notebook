# C01-L16 Practical assignment: hints

Open one hint at a time, and only after a real attempt at that part.

<details><summary>Hint 1: whose stories are these?</summary>

The customer wants to **know** what is in a drink so they can decide whether it is safe for them. The shop manager wants to **record** allergens accurately and keep them up to date. Write each story from that person's point of view: "As a ..., I want ..., so that ...". The "so that" part is the reason; for the customer it is about safety, not curiosity.
</details>

<details><summary>Hint 2: acceptance criteria that cover failure</summary>

Ask "what happens when the data is missing or wrong?" For a safety feature the dangerous case is **silence**: an item with no allergens entered looks the same as an item with no allergens. A good failure criterion makes those two cases look different to the customer (for example, "Allergen information not available, ask staff"). For the manager, consider what happens if they try to save an item without completing the allergen section.
</details>

<details><summary>Hint 3: a non-functional criterion</summary>

Non-functional means a quality, not a feature: speed, accessibility, security, auditability. Ideas: the allergen labels must still be readable when text is enlarged or read by a screen reader; the menu page must still load within a stated time; every change to allergen data must record who made it and when. Make it measurable.
</details>

<details><summary>Hint 4: the nine stages</summary>

Use the section 5.1 table as a pattern and rewrite every row for allergens. Check that your order is plan, design, build, test, release, deploy, operate, monitor, feedback, and that every row has a named role (product owner, developer, tester, operations engineer, shop manager, support desk ...). Think about design questions specific to this feature: where are allergens stored (a new table or a column on menu items?), which API returns them, and how will you know if items are missing allergen data in production?
</details>

<details><summary>Hint 5: one concrete test per level</summary>

- **Unit:** a single function, for example one that turns a list of allergen codes into the label the customer sees, or that decides whether an item's allergen data is complete.
- **Integration:** the API reading allergens from a test database and returning them in JSON.
- **End-to-end:** a script that saves allergens in the admin page and then checks the customer menu shows them.
- **UAT:** a shop manager enters the allergens for their real menu in staging and checks them against the supplier's product sheets.

Link each one to the criterion it proves, by number.
</details>

<details><summary>Hint 6: drift, change type and rollback</summary>

Drift: what would be different about menu data in staging compared with production? (Think about how many items there are, whether they were entered by real managers, special characters, seasonal items.) Change type: is this a routine, pre-approved change, a planned new feature, or a fix for something broken right now? For rollback, say what you would restore (application versions, and what happens to allergen data already entered) and the check that proves the rollback worked.
</details>

<details><summary>Hint 7: choosing a delivery model</summary>

Safety does not automatically mean waterfall. Ask: are the requirements fixed by an external contract or regulator, or are they mostly known but likely to be refined by shop managers and customers? Is the feature small or large? Could you deliver it in slices (data entry first, customer display second)? A good justification names the property of the feature that drives your choice and says how you will handle the safety risk within that model.
</details>
