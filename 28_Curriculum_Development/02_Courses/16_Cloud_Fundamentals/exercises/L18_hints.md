# C16-L18 Troubleshooting: access denied: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: one fault per root cause</summary>

Start from a working policy set and make five small mutations, each producing a different evaluator reason: a typo in a resource name (implicit deny, no near miss); an extra Deny statement on an identity (explicit deny in identity); a guardrail Deny with an `unless` list of allowed regions (explicit deny in guardrail, and the request runs in another region); a Deny with an `unless` source range on a resource (explicit deny in resource); a stale `condition` such as `mfa: true` on a statement used by automation (implicit deny with a near miss).
</details>

<details>
<summary>Hint 2: writing the five requests</summary>

One request per fault, each of which *should* succeed once repaired. Copy the format of the lab's `requests_failing.json`: `id`, `principal`, `action`, `resource`, `context` (include `region` if you use a region guardrail, `source_ip` if you use a network condition, and `mfa` if you use the MFA condition).
</details>

<details>
<summary>Hint 3: the must-deny list</summary>

Ask for each role: what is the nearest thing it must never be able to do? Include one case that tests each fix's boundary: a request from outside the allowed range, a request in a forbidden region, a role that must not have the permission you just granted. Eight cases is the minimum; more is better.
</details>

<details>
<summary>Hint 4: the runbook table</summary>

Five rows, three columns: category, the evaluator evidence (the exact phrase in brackets, or a near-miss line), and the safe fix. Add a seventh step to the method: "should this request succeed at all?" It is the step people skip.
</details>

<details>
<summary>Hint 5: testing the runbook</summary>

Reset your broken files, wait a day or give them to someone else, and follow only your runbook. Note every moment you had to guess. Each guess is a missing sentence in the runbook; add it.
</details>

<details>
<summary>Hint 6: self-review checklist</summary>

- Five different categories, five different evaluator reasons?
- After the fix, `--requests` shows five ALLOW and `--tests` exits 0?
- No `"*"` as an action or resource added anywhere?
- The guardrail untouched (the request changed instead)?
- No real secrets or account numbers?
</details>
