# C16-LAB04 Open a cloud account with MFA, a budget alert and a working CLI

> Lesson: [C16-L04 Your first cloud account, safely](../../lessons/L04_Your_First_Cloud_Account_Safely.md) · Tier: `cloud-free` · Automation: manual · About 90 minutes · Status: draft · **Optional**: no later required lab depends on an account

## Objective

Secure a new cloud account with MFA, create a USD 5 monthly budget with alerts at 50, 80 and 100 percent **before** any resource exists, install the provider CLI, sign in with a non-owner identity and prove, with command output, which identity acts and which budget exists.

## Environment and cost

- One account of your choice: AWS, Azure or Google Cloud. A phone with an authenticator app or a security key. Bash or PowerShell.
- **Cost warning.** Following these steps creates **no billable resource**. Budgets and alerts are free on all three providers at this scale (verify the current terms in each console). The risk is *not following the order*: creating a resource before the budget exists, or leaving one running. Providers may ask for a payment card to open an account even for free offers, and may place a small temporary authorisation hold. Read the current free-offer terms on the provider page before you sign up (AWS: https://aws.amazon.com/free/ ; Azure: https://azure.microsoft.com/en-us/free/students/ ; Google Cloud: https://cloud.google.com/free ). If you do not want to give a card, use the **walkthrough path** below.
- **Do not create any VM, database, storage or network in this lab.**

## Prerequisites

C16-L04 read (especially 4.2 to 4.5). C16-L03 for the region idea.

## Tools and versions

AWS CLI v2, Azure CLI or Google Cloud CLI (current versions; follow the provider's current installer page for your OS). Bash 4+ for `check.sh`. Command names and output change between CLI versions; where a command fails, use `--help`.

> **Authoring status.** This lab was **not run against a real cloud account** by its author. The console steps are described from the providers' documented flows and may differ in wording from today's screens. The offline scripts (`setup.sh`, `solution.sh`, `check.sh`, `cleanup.sh`) were run in Git Bash on Windows. A person must validate the console steps before the lab is marked validated.

## What you will build

```text
~/c16-lab04/evidence.txt   five sections: MFA, identity check, budget listing, tags and naming, free offer and cleanup
```

Nothing is built in the cloud except an MFA enrolment, a second identity and a budget.

## Steps: real account path

**Step 0. Prepare the local evidence file.**

```bash
bash setup.sh
```

**Step 1. Create the account.** Use an e-mail address you read daily (for a company, a shared mailbox, not a person's). Choose a long unique password from a password manager. Complete the verification the provider asks for.

**Step 2. Enable MFA on the owner identity immediately.**
- AWS: sign in as the **root user**, open the account menu, "Security credentials", "Multi-factor authentication (MFA)", assign a device (authenticator app, passkey or security key). Add a second MFA method if offered.
- Azure: the owner is the account that created the subscription; open the Microsoft account security page (or Microsoft Entra security info) and add an authenticator app or security key; keep recovery information.
- Google Cloud: sign in with the Google account; open "Security", turn on 2-Step Verification with an authenticator app, passkey or security key, and save backup codes.

Why: the owner identity can close the account and change billing. Do not create access keys for it.

**Step 3. Create the budget first.** USD 5 (or equivalent), monthly, three alerts at 50, 80 and 100 percent of actual spend, e-mailed to a mailbox you read.
- AWS: Billing and Cost Management, **Budgets**, create a cost budget, monthly, fixed amount 5, add three alert thresholds (50, 80, 100 percent of budgeted amount) with your e-mail.
- Azure: Cost Management + Billing, **Budgets**, add a budget for the subscription scope, monthly, amount 5, three alert conditions (50, 80, 100 percent) with your e-mail.
- Google Cloud: Billing, **Budgets & alerts**, create a budget for your billing account, monthly amount 5, threshold rules 50, 80 and 100 percent with e-mail notifications.

Why: alerts lag and do not stop spending, so keep the amount small and the e-mail monitored.

**Step 4. Create a non-owner identity and sign in with it.**
- AWS: enable IAM Identity Center (or create an IAM user) with an administrator-level permission set **for yourself only**, then `aws configure sso`.
- Azure: create a second user in Microsoft Entra ID and assign it a role such as Contributor on the subscription, or sign in with your own non-owner user; `az login`.
- Google Cloud: use a second Google account (or your normal one if the owner is a separate account) with a project role, `gcloud auth login`.

**Step 5. Install and configure the CLI, then run the identity check.**

```bash
aws sts get-caller-identity           # or: az account show --output table   or: gcloud config list
```

Expected for AWS (fake values):

```text
{
    "UserId": "AROAEXAMPLEID:asha-learner",
    "Account": "123456789012",
    "Arn": "arn:aws:sts::123456789012:assumed-role/learner/asha-learner"
}
```

If the identity ends in `:root` or is the owner, sign out and use the non-owner identity.

**Step 6. List the budget with the CLI.**

```bash
aws budgets describe-budgets --account-id 123456789012     # your own 12-digit id
# or: az consumption budget list
# or: gcloud billing budgets list --billing-account=<your-billing-account-id>
```

Expected: one budget, amount 5, monthly, and (for AWS use `aws budgets describe-notifications-for-budget --account-id <id> --budget-name <name>`) three notifications at 50, 80 and 100 percent. If the CLI command shows no thresholds, copy the thresholds from the console page into your evidence text as well.

**Step 7. Check the default region or location** (`aws configure get region`, `az account list-locations`, `gcloud config get-value compute/region`) and set an Indian region as default if you wish.

**Step 8. Write `~/c16-lab04/evidence.txt`.** Replace each `TODO` with the redacted output and answers. Replace account numbers with `123456789012`-style placeholders, delete e-mail addresses, and never paste keys.

**Step 9. Check.**

```bash
bash check.sh
```

```text
PASS no TODO left
...
ALL CHECKS PASSED
```

## Steps: walkthrough path (no account)

1. Run `bash setup.sh`, then `bash solution.sh` to see a complete **sample** evidence file with fake identifiers (it begins `MODE: SAMPLE-WALKTHROUGH`).
2. Read each section and write, in your own words in `evidence.txt` (keep `MODE: SAMPLE-WALKTHROUGH`), what the step achieves and which risk it removes. You may reuse the sample output as the "output" lines but must explain each.
3. Open one provider's free-offer page and record the end date and the consequence in section 5.
4. `bash check.sh` must pass.

## Validation

`check.sh` is offline and checks that the evidence file: has no `TODO`; declares its mode; describes MFA and recovery; contains identity-check output that is not root; shows thresholds 50, 80 and 100, a monthly budget of 5; lists the four tags and a naming convention; describes the free offer and cleanup; contains no obvious secret (AWS key IDs `AKIA`/`ASIA`, private key blocks, `aws_secret_access_key`). It cannot prove you really did the steps.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Unable to locate credentials` / `Please run az login` | Not signed in or session expired | Re-run the sign-in command |
| Identity ends in root | CLI configured with the owner | Sign in with the second identity; delete owner access keys |
| Budget not in the CLI list | Wrong account, subscription or billing account selected, or the budget was created at another scope | Check the identity output, then the scope on the budget page |
| No alert e-mail yet | Billing data lags; usage is zero so nothing crossed 50 percent | Normal; confirm the recipient addresses on the budget |
| Console shows nothing | Wrong region or subscription selected | Use the selector at the top of the console |
| Free-offer page differs from this lab | Terms changed | Trust the provider page, and note the date in your evidence |
| `check.sh` complains about 5 | The monthly amount was written as `USD 5.00` or `five` | Write `5` or `5.0` as a number next to the budget name |

## Cleanup

Nothing billable was created. To tidy up:

1. Keep the account, MFA and budget if you will use the account later. They cost nothing.
2. If you want to remove everything: delete the budget (console), delete the second identity, and either close the account (provider's "close account" process in the console, check the current terms) or leave it with no resources.
3. Local: `bash cleanup.sh` removes `~/c16-lab04` (the evidence file). Run `aws configure list-profiles`, `az account clear` or `gcloud auth revoke` to remove stored local sign-ins on a shared machine.
4. **Verify**: list resources in each console (should be empty) and look at the billing page next day (should show zero or free-plan usage).

## Stretch goals

- Add a budget **action** or a notification to a chat channel and describe what it can and cannot stop.
- Set `expiry` and `owner` tags on a budget or resource group and write the cost-allocation steps for your provider.
- Write a one-page break-glass procedure for the Brewbase owner account.
