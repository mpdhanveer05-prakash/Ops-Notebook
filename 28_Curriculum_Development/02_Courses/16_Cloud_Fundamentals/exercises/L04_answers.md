# C16-L04 Your first cloud account, safely: knowledge check answers

1. **b) enable MFA on the owner identity.** Before anything is created, protect the identity that can do everything. (a) creates cost before a budget exists; (c) shares the most powerful credential; (d) creates a long-lived credential on the owner, the classic mistake.

2. **Budget alert versus cap.** A budget alert **notifies**; it does not stop or delete anything. Two reasons it may fail to prevent a large bill: (1) billing data lags by hours, so a fast-growing cost passes the threshold before the alert is sent; (2) nobody reads the mailbox or acts on the alert; (3) a forecast alert may not trigger for a sudden spike; (4) the cost keeps accruing until a person or an automation stops the resource. A cap needs a built-in spending limit (on some free or student offers) or automation you build and test.

3. **Identity ends in `:root`.** You are acting as the account's root user, the owner with unlimited power (including closing the account and changing billing). It is a problem because anything that steals those credentials gets everything, and keys on root are never advisable. Sign out of that profile, delete any root access keys, enable MFA on root if not yet done, and configure the CLI with a non-owner identity (for example via `aws configure sso`).

4. **Containers.** AWS: **account** (billing and security boundary). Azure: **subscription** (inside a tenant, which is the identity directory). Google Cloud: **project** (linked to a billing account, often under an organisation).

5. **Three things to check, in order:** (1) the region (CLI default or `--region`; console region selector); (2) the account, subscription or project and the identity currently in use (`aws sts get-caller-identity`, `az account show`, `gcloud config list`), since you may be signed in to a different one; (3) whether the resource still exists and its state: it might be stopped, terminated or in a different resource group, or filtered by a tag or state option in the list command. Also check permissions: a missing permission can show an empty list.

6. **Free offers.** *Credit-based plan:* when the credit or time runs out, the account is limited or closed unless upgraded to a paid plan, and resources may stop. *Time-limited trial plus 12 months of included services:* the trial credit expires; included services end at the stated date or when usage exceeds limits, after which usage is billed on a paid account. *Always-free allowance:* continues without an end date but only within small monthly limits; use above them is billed. Terms change, so verify them.

7. **Tags.** `owner=asha`, `environment=learning`, `cost-centre=brewbase-course`, `expiry=2026-12-01` (any valid values; the expiry is a date after which the resource should be deleted).

8. **Cloud9.** AWS Cloud9 is closed to new customers (DEP-16), and a free "sandbox" environment of the kind the tutorial assumes may no longer exist (compare Microsoft Learn sandboxes, DEP-69). A 2021 tutorial's first step can fail for reasons that have nothing to do with you. Check the date, use the provider's CloudShell, a local editor or a codespace, and use your own account with a budget instead of a retired sandbox.

9. **Identity check.** Example answer (from the sample): identity is an assumed role named `learner` for user `asha-learner`, account 123456789012 (fake), region as set in the profile. The answer must name the identity (and say it is not root), the account, subscription or project, and the region or location, or state that none is set. Learners without an account may use the sample output in the lab.
