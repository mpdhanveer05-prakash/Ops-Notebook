# C16-L16 Cloud identity and access management concepts: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: how to start the actor table</summary>

Write one row per actor and fill the columns in this order: identity type, where its credentials come from, then the permissions as sentences with a verb and a noun ("receive messages from the order queue"). If you cannot say the sentence, you cannot write the statement. Programs get workload identities; people get groups; the pipeline assumes a role.
</details>

<details>
<summary>Hint 2: from a sentence to a statement</summary>

Each sentence becomes one statement: the verb is the action (`queue:Receive`), the noun is the resource (`queue/order-processing`). Group several actions on the same resource in one statement. Copy the format of `policies/brewbase.json` in the lab: `sid`, `effect`, `actions`, `resources`. Put per-role statements under `identity_policies` using the role name as the key.
</details>

<details>
<summary>Hint 3: making the backup bucket immutable</summary>

That is a property of the bucket, so use a resource policy under `resource_policies` keyed by the bucket name: a Deny for `storage:DeleteObject*` for principals `["*"]` on `bucket/brewbase-backups/*`. Do not give the backup job a delete action at all, as well; two layers are cheap.
</details>

<details>
<summary>Hint 4: choosing the twelve tests</summary>

Start with four "must allow" cases, one per workload actor. Then write the "must deny" cases by asking, for each actor, "what is the most tempting wrong thing it could do?" (worker sends to the queue, inventory reads the orders database, backup deletes a dump, any role reads a secret that is not its own). Add one case for a role that does not exist.
</details>

<details>
<summary>Hint 5: proving the explicit deny test</summary>

You need a case where an Allow and a Deny both match. Give the backup job `storage:*` temporarily on the backup bucket, confirm the delete test still returns Deny with reason "explicit deny in resource", then narrow the Allow again. The test case you keep should name the explicit deny in its `name`.
</details>

<details>
<summary>Hint 6: self-review checklist</summary>

- Any `"*"` as a whole action or as a whole resource? Remove it.
- Every must-deny test passes for the right reason (read the reason text, not only PASS)?
- Could you explain each statement in one sentence to a new colleague?
- Are there secrets, keys or real account numbers in any file? There must not be.
</details>
