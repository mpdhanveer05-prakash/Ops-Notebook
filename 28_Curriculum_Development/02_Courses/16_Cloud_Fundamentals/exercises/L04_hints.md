# C16-L04 Your first cloud account, safely: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the order of operations</summary>

Owner MFA first, then the budget, then the second identity and the CLI. If you are not sure whether you did a step, check: can the owner sign in without a second factor? Is there a budget in the console? Does the identity check print an identity that is not the owner?
</details>

<details>
<summary>Hint 2: the identity check shows the wrong identity</summary>

Run the check, read the line that names the user, role or e-mail. On AWS an `Arn` containing `:root` or `iam::<account>:root` is the owner. Sign out of the CLI profile, then sign in again with your non-owner identity (`aws configure sso`, `az login`, `gcloud auth login`). On Azure and Google, confirm the account shown is not the one that created the subscription or billing account.
</details>

<details>
<summary>Hint 3: showing the three thresholds</summary>

The CLI listing may show the budget but not always every notification. For AWS use `aws budgets describe-notifications-for-budget` with your budget name. For Azure and Google, copy the threshold list from the console budget page into the evidence file in plain text ("50 percent", "80 percent", "100 percent").
</details>

<details>
<summary>Hint 4: redacting</summary>

Replace account numbers with `123456789012`, remove e-mail addresses, and never paste key IDs or tokens. If `check.sh` reports a possible secret, remove the line; if it was real, treat the credential as leaked and rotate it.
</details>

<details>
<summary>Hint 5: no account</summary>

Use `bash solution.sh` to create the sample, then rewrite each section in your own words, keep `MODE: SAMPLE-WALKTHROUGH`, and record the real end date and consequence from one provider's free-offer page, checked today.
</details>
