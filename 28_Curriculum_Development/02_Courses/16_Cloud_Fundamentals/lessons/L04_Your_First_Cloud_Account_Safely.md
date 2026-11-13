---
id: C16-L04
course: C16
module: C16-M1
title: Your first cloud account, safely
level: beginner
type: hands-on
estimated_minutes: 90
prerequisites: [C16-L03]
environment: cloud-free
cost: "Free if you follow the steps: no billable resource is created. Optional lab; free-offer terms must be verified at sign-up."
tools: ["One cloud account of your choice (AWS, Azure or Google Cloud), optional", "An authenticator app or a security key for MFA", "The provider's CLI: AWS CLI v2, Azure CLI or Google Cloud CLI", "Bash or PowerShell"]
diagrams: []
labs: [C16-LAB04]
deprecations: [DEP-17, DEP-69, DEP-16]
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Your first cloud account, safely

## 1. Lesson introduction

Every cloud story told in a security or finance meeting starts the same way: someone opened an account in a hurry. They used one e-mail address and a weak password, did everything as the all-powerful owner, never set a budget, and left a test server running over a long weekend. The ending varies. In one version a stolen password lets an attacker start hundreds of servers to mine cryptocurrency on the account holder's bill. In another, a forgotten database bills quietly for months. In a third, a learner follows an old tutorial that depends on a sandbox that no longer exists, and spends an evening debugging a problem that has no solution.

This lesson is about the first hour, which sets the pattern for everything after it. You will learn the top-level containers each provider uses (account, tenant, subscription, project), protect the owner identity with multi-factor authentication and then stop using it, create a **budget with three alert thresholds before creating any resource**, compare the free offers honestly, install and configure the command-line tool, and find out which identity and region the tool is using. You will also learn the **cleanup habit**: list, delete, verify the list is empty.

**This lesson is optional to do for real.** The rest of the course does not require an account: every required lab runs locally. If you do not want to give a payment card to a provider, or cannot, read the lesson and follow the provided walkthrough with sample output in LAB04. If you do open an account, the lesson tells you exactly how to keep it at no charge, and how to check that.

**The problem this lesson solves:** the most expensive and dangerous cloud mistakes (a compromised owner account, a surprise bill, a forgotten resource) are all preventable in the first hour with five small steps. Doing them first turns "careful" into a habit instead of an afterthought.

## 2. Prerequisites

- [C16-L03](L03_Deployment_Models_Regions_And_Availability_Zones.md): regions and why a resource can "disappear" if the wrong region is selected.
- Using a terminal and installing a program (C02, or the equivalent on your OS).
- A mobile phone with an authenticator app, or a hardware security key, for MFA.
- A payment method is likely to be requested by the provider to open an account, even for free offers. Students may qualify for offers that do not require a card (see 4.4). You decide whether to proceed; nothing later depends on it.

**Self-check:**

1. What is multi-factor authentication? (Proving who you are with two or more different kinds of evidence, for example a password plus a code from your phone.)
2. What is a region? (A geographic area where the provider runs data centres.)
3. What is the difference between "free" and "free for a limited time"? (A limited-time offer ends, and what is then billed is what you left running.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Secure a new cloud account by protecting the owner identity with MFA and stopping its daily use.
2. Create a budget with email alerts at 50, 80 and 100 percent before creating any resource.
3. Compare credit-based, trial and always-free offers and explain what happens when each ends.
4. Configure the provider CLI and verify which identity and region it uses.

## 4. Conceptual explanation

### 4.1 The top-level containers

Every provider organises everything you own under a top-level container. The names differ and so do the details, but the roles are similar.

| Idea | AWS | Microsoft Azure | Google Cloud |
|---|---|---|---|
| The unit that holds resources and is billed | **Account** | **Subscription** (inside a tenant) | **Project** (under a billing account) |
| The identity directory | The account's IAM, or IAM Identity Center for people | **Tenant** (Microsoft Entra ID) | Google identities (Cloud Identity or Google accounts), an **organisation** for companies |
| Grouping of accounts or subscriptions | AWS Organizations | Management groups | Folders under an organisation |
| Grouping of resources inside the unit | Tags, resource groups | **Resource group** | Labels, folders |
| Who pays | The account (or the organisation's management account) | The subscription's billing account | The linked **billing account** |

Three takeaways:

1. **The container is a boundary for permissions, billing and cleanup.** Deleting a whole Google Cloud project or removing an Azure resource group removes everything inside it, which makes them useful for the experiments you will run, and dangerous for production. Use a separate container for learning.
2. **Names are not interchangeable.** An "account" in AWS is a billing and security boundary, closer to an Azure subscription than to an Azure account. Do not carry the word across providers without checking.
3. **Companies use many containers**, for example one per environment (development, test, production) or per team, with an organisation above them applying shared rules. A single personal account is fine for learning.

### 4.2 The owner identity, MFA and break-glass practice

When you sign up, you create a very powerful identity: the **root user** in AWS, the account administrator or Global Administrator for the tenant in Azure, or the Google account that owns the project and billing. This **owner identity** can do anything, including closing the account, changing billing and deleting every resource. Because of that power it is the first target of attackers.

Three rules apply on every provider:

1. **Protect it with MFA immediately.** Use an authenticator app or, better, a hardware security key or a passkey, which resists phishing. SMS codes are the weakest option. Register a second MFA device or save recovery codes in a safe place, so that losing your phone does not lock you out for ever.
2. **Stop using it for daily work.** Create a second identity with only the permissions you need (an administrator-level identity for yourself in a learning account is acceptable; in a company it would be narrower) and use that. Use the owner only for the few tasks that require it, such as changing the support plan or closing the account. Never create **access keys** for the owner identity; long-lived keys on the most powerful identity are the classic cause of disaster.
3. **Know your break-glass procedure.** A break-glass account is an emergency identity kept for the day when normal access fails (for example the single-sign-on service is down). It has strong credentials stored offline, its use is alerted, and each use is reviewed. For a personal learning account the equivalent is: write down where your recovery codes and second MFA device are kept.

In a company the owner identity is typically held by two people with a shared mailbox (not one person's address) so that nobody leaving the company takes the account with them.

### 4.3 Budgets, alerts and why neither is a hard cap

A **budget** is a named spending threshold for a period, usually a month, with **alerts** that notify you (by e-mail, or to a messaging system) when actual or forecast spending crosses a percentage of it. All three providers offer budgets at no extra charge at the scale of a learning account (verify the current terms when you create them).

For this course: a monthly budget of **USD 5** (or the equivalent in your currency) with alerts at **50 percent, 80 percent and 100 percent**.

**A budget alert does not stop spending.** Three properties of alerts are worth knowing:

- They **lag**: usage data reaches the billing system after a delay, which can be hours. A resource can run up cost between the time it starts and the time the alert arrives.
- They **notify**; they do not delete or stop anything by themselves.
- Cost shown near the alert time is an estimate; the invoice is the final number.

A **hard cap**, a setting that makes spending stop at a limit, is **not** simply a budget. Depending on the provider and the offer it requires one of: a built-in spending limit on certain free or student offers, which disables resources when the credit is exhausted; or an automation you build yourself (for example, a budget alert that triggers a function that stops resources or detaches billing). Such automation needs care because stopping resources abruptly may break things, and it needs to be tested. Know before you start what protection your particular offer has.

### 4.4 Free offers compared

Providers offer three kinds of "free". The details change, so **verify the current terms on the provider's page before you rely on them**; the amounts and durations below are what the course's research recorded and are for orientation only.

| Kind | How it works | What happens when it ends |
|---|---|---|
| **Credit-based plan** | You get an amount of credit to spend on most services for a limited time | When the credit or the time runs out, the account is limited or closed, or you must upgrade to paid; resources may be stopped or deleted |
| **Time-limited trial plus included services** | A trial credit for a short period, plus selected services free for a longer period (for example 12 months) within usage limits | The trial credit expires; free services end at the stated date; use beyond limits is billed once the account is paid |
| **Always-free allowance** | A monthly allowance of certain small services with no end date | Use above the allowance is billed on paid accounts |

As of this lesson's research (late 2025), the three providers' offers were:

- **AWS:** accounts created on or after **15 July 2025** begin on a **credit-based Free plan** (a period of up to six months and credits recorded as up to USD 200 in total, with part earned by completing activities; check the current page). The older 12-month free tier applies to accounts created before that date. A free-plan account can be upgraded to a paid plan, which unlocks all services; the account must be upgraded or it is limited or closed when the plan ends. **This replaced the old model that many tutorials describe.** (DEP-17.)
- **Azure:** a free account gives a time-limited credit, some services free for 12 months and some always free. **Azure for Students** offers credit to eligible students, often without a credit card. Some offers have a **spending limit** that disables resources when credit is used up.
- **Google Cloud:** a free trial with credit for a limited period, plus **Always Free** usage limits on selected products, which continue after the trial on a paid account.

Compare by asking four questions: Is a payment card required? What is the end date and what happens at the end? Is there a hard stop when credit is used, or can I be billed beyond it? Which services are included? Never assume.

**Retired sandboxes and tutorials that fail.** Many old tutorials assume free sandbox environments that no longer exist. Examples recorded in the course research: **Microsoft Learn sandboxes** are no longer available (DEP-69), so Learn modules that depended on them now need your own Azure subscription; **AWS Cloud9**, a browser IDE, is closed to new customers (DEP-16), so tutorials starting "open Cloud9" fail for new accounts, and you should use the provider's CloudShell, a local editor, or a codespace instead. If a tutorial's first step fails and you cannot see why, check its date and whether the service it assumes still exists.

### 4.5 Provider CLIs and browser-based cloud shells

Recall from C16-L01 that the CLI is a client of the control-plane API. Each provider ships one:

| Provider | CLI | Identity check | Browser-based shell |
|---|---|---|---|
| AWS | `aws` (AWS CLI version 2) | `aws sts get-caller-identity` | AWS CloudShell |
| Azure | `az` (Azure CLI) | `az account show` | Azure Cloud Shell |
| Google Cloud | `gcloud` (Google Cloud CLI) | `gcloud config list` and `gcloud auth list` | Google Cloud Shell |

A **cloud shell** is a terminal in your browser, pre-installed with the CLI and already signed in as you. It needs nothing installed locally and is useful for a first test. Its disk is small and may be reset after inactivity, so do not keep important files there. A local CLI is better for real work and scripts.

Authentication from the command line should use **short-lived credentials from a sign-in flow** (for example `aws configure sso`, `az login`, `gcloud auth login`) rather than long-lived access keys pasted into files. Short-lived credentials expire, so a leak is time-limited. Credentials stored by these tools live in your home folder; treat that folder like a password store.

### 4.6 Default region and why resources appear "missing"

The CLI has a **default region** (AWS) or default location settings (Azure and Google Cloud have per-resource locations and configurable defaults). If the default is not the region where you created something, `list` commands show nothing and the console shows an empty list. Nothing is lost; you are looking in a different place. The first diagnostic for "my resource disappeared" is always: which region, which subscription or project, which identity am I using now? The identity check commands above also show some of that.

### 4.7 Tagging and naming from day one

A **tag** (AWS and Azure) or **label** (Google Cloud) is a key and value attached to a resource. Four tags, from the first resource, make cost, ownership and cleanup possible:

| Tag key | Example value | Why |
|---|---|---|
| `owner` | `asha` | Who to ask, and who to bill back |
| `environment` | `learning` | Separates test from production |
| `cost-centre` | `brewbase-course` | Lets the bill be split by purpose |
| `expiry` | `2026-12-01` | A date after which the resource should be deleted; a scheduled review can find expired ones |

Provider rules differ (allowed characters, case, maximum number of tags, whether the tag is usable for cost reports only after it is activated), so check the current documentation. A **naming convention** matters just as much: a name like `bb-learn-web-01` (company, purpose, role, number) is searchable and self-explanatory, where `test2` is not.

### 4.8 The cleanup habit: list, delete, verify

For any lab that creates resources, end with three steps:

1. **List** everything that exists in the account in the region(s) you used (by tag if you have tagged consistently).
2. **Delete** it, in reverse order of dependency (the VM before its network, the data before its storage).
3. **Verify** that the list is now empty, and look at the billing page the next day to confirm costs have stopped.

The habit has one more half: **set an end date when you create**. If you created something for a three-hour lab, write "delete by" in the `expiry` tag. In this course the required labs create nothing in a cloud account. For the optional cloud labs (LAB04 and LAB12) the cleanup is part of the instructions, and the lesson text says what costs money if you leave it.

## 5. Architecture and working principles

### 5.1 What happens when you sign up

Signing up creates three things: an **identity** (your login), a **billing relationship** (a payment method and an agreement) and a **container** (account, subscription or project) with defaults. A verification step, often an SMS or a small card authorisation, protects the provider against fraud. Cards may be checked with a small temporary hold, and some providers check that the account holder is a real person. These are normal.

### 5.2 How the billing pipeline works, and why alerts lag

Every resource emits **usage records** (this VM ran for an hour, this disk had so many gigabytes). A billing system collects them, prices them, applies credits and discounts and publishes cost data. The pipeline is not instant, so budgets and cost dashboards show data that is hours old. A budget alert at 80 percent therefore means "80 percent as of a few hours ago". Set thresholds with a margin and keep the monthly budget small for a learning account so that even a late alert limits the damage.

### 5.3 Least privilege and the second identity

A second identity with only the needed permissions reduces what a stolen credential can do. In a learning account, giving yourself broad administrative rights is common, but use a separate identity from the owner. Why: if you accidentally paste your CLI credentials in a public place, the attacker gets an administrator, but not the power to close the account, change the payment method or remove MFA. In a company, permissions are then narrowed role by role (C16-L16).

### 5.4 Cost anomaly awareness

Some providers offer **cost anomaly detection** or similar tools that learn your normal spending and notify when something looks unusual. They are additional to budgets and may be free or paid, so check the current terms. A budget catches "total too high"; anomaly detection catches "something started that is not normal".

## 6. Real-world engineering examples

Illustrative scenarios.

**Example 1: the keys in the repository.** An engineer commits a file containing cloud access keys to a public repository. Within minutes automated scanners find them and start expensive servers in several regions. The bill is large before the next day's budget alert. Protections that would have helped: no long-lived keys on powerful identities, secret scanning on the repository, a small budget, a restricted default permission set, and a quota that limits how many large instances the identity can start.

**Example 2: the budget that did not stop anything.** A student sets a USD 10 budget alert, then leaves a managed database running through a break. The alert e-mail arrives on a mailbox that the student does not read. The budget did exactly what it is designed to do, it notified, and the spending continued. The fix is a monitored mailbox, plus the cleanup habit.

**Example 3: the lost phone.** A founder is the only person with MFA on the owner identity, and the MFA lives on one phone. The phone is lost. Without recovery codes or a second device, regaining access takes days of identity verification with the provider. A second MFA device and stored recovery codes would have made it a ten-minute job.

**Example 4: the wrong region.** A learner runs a tutorial in one region, then opens the console later with another region selected. "My server has gone!" It had not: every list shows only the selected region. Reading the region selector first is a thirty-second fix.

## 7. Technical demonstration

The commands below show what the checks look like in each provider. **Run only the section for your provider, and only if you have an account.** If you do not, read the output to see what success looks like; the lab includes the same sample output. All account numbers, names and e-mail addresses in the examples are fake. Never paste your real account identifiers or credentials into public places.

### 7.1 Install and sign in

AWS (AWS CLI v2, Linux/macOS/Windows; follow the current installer page for your OS):

```bash
aws --version
aws configure sso            # follow the prompts; choose a non-root identity
aws sts get-caller-identity --profile my-profile
```

```text
aws-cli/2.x.x Python/3.x.x ...
{
    "UserId": "AROAEXAMPLEID:asha",
    "Account": "123456789012",
    "Arn": "arn:aws:sts::123456789012:assumed-role/learner/asha"
}
```

The `Arn` tells you **which identity** is acting. If it ends in `:root`, stop: you are using the root user, which you should not do for daily work.

Azure:

```bash
az --version
az login
az account show --output table
```

```text
EnvironmentName    HomeTenantId   IsDefault    Name                State    TenantId
AzureCloud         aaaa-0000...   True         Azure subscription 1  Enabled  aaaa-0000...
```

Google Cloud:

```bash
gcloud --version
gcloud auth login
gcloud config list
```

```text
[core]
account = asha@example.com
project = brewbase-learning
```

### 7.2 Check the region or location

```bash
aws configure get region         # AWS: default region
az account list-locations --query "[?metadata.regionType=='Physical'].name" -o tsv | head -n 5   # Azure: available locations
gcloud config get-value compute/region   # Google: default region (may print "(unset)")
```

If the AWS command prints nothing, no default region is set; set one with `aws configure set region ap-south-1` (the Mumbai region), or pass `--region` on each command.

### 7.3 Create and list a budget from the command line (after creating it in the console)

You can create budgets in the web console. The CLI lets you confirm they exist and what thresholds they have. Examples (placeholders in angle brackets):

```bash
aws budgets describe-budgets --account-id <your-12-digit-account-id>
az consumption budget list
gcloud billing budgets list --billing-account=<your-billing-account-id>
```

For AWS the output lists each budget with its `BudgetName`, `BudgetLimit` and `TimeUnit`; for Azure the name, amount and time grain; for Google the display name and amount. Command names and required permissions change between versions, so if a command is not found, run it with `--help` and check the current documentation. (This lesson's commands were **not** run against a real account in authoring; see the status note in the lab README.)

## 8. Hands-on lab

**C16-LAB04: Open a cloud account with MFA, a budget alert and a working CLI** (tier: cloud-free, optional, no billable resource, about 90 minutes). Instructions: `labs/LAB04_Open_A_Cloud_Account_With_MFA_A_Budget_Alert_And_A_Working_CLI/README.md`.

You will: enable MFA on the owner identity, create a non-owner identity, create a USD 5 monthly budget with alerts at 50, 80 and 100 percent, install and configure the CLI, and capture evidence (CLI output of the identity and the budget list; no screenshots, and with account numbers redacted). A **walkthrough with sample output** is provided so that learners without an account can follow the same steps. A small script, `check.sh`, validates the evidence file you save. The lab is **manual** because it needs a real account and a person to complete the provider's sign-up and MFA steps.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| CLI says "Unable to locate credentials" or "not logged in" | No sign-in on this machine, or an expired session | Re-run the sign-in (`aws sso login`, `az login`, `gcloud auth login`) |
| Identity check shows the owner/root identity | You configured keys or login with the owner | Create a second identity and sign in with it; delete any owner access keys |
| `list` shows nothing although you created something | Wrong region, subscription or project | Check the region, `az account show`, or the project in `gcloud config list` |
| No budget alert e-mail arrives | Alerts go to a mailbox you do not read, or the filter treats them as spam, or data lag | Use a monitored address, check spam, and wait for the billing data to arrive |
| Tutorial fails at step 1 | It uses a retired sandbox or service (Learn sandbox, Cloud9) | Check the date; use your own subscription, CloudShell or a local editor |
| Locked out after changing phone | MFA lived on the old phone only | Use recovery codes or the second device; register two methods next time |
| Charges after "free" ended | A trial or free plan ended and resources continued to run | List and delete; set the budget before you start; set an expiry tag |
| "Free tier" tutorial promises 12 months, you have credits instead | The offer for new accounts changed (DEP-17) | Read the current offer page before you start |
| Cannot open an account | No card, region restrictions or verification issue | Skip it: the walkthrough gives you the knowledge, and no required lab depends on an account |

## 10. Best practices

1. **Order of operations:** secure the identity (MFA), create the budget, then create anything else. Not the other way round.
2. **Use the owner identity almost never.** No access keys on it. Two MFA methods or stored recovery codes.
3. **Create a second identity for daily work** and sign in with short-lived credentials.
4. **Budget small and alert early:** 50, 80 and 100 percent to a mailbox you read; accept that alerts lag and do not stop spending.
5. **Know the end of your free offer** (date and consequence) and put it in your calendar.
6. **Tag every resource** with owner, environment, cost-centre and expiry; use a naming convention.
7. **Clean up the same day:** list, delete, verify empty, and check the bill next day.
8. **Keep learning and real work in separate containers.** A learning project or subscription can be deleted whole.
9. **Never put credentials in code, chat or screenshots.** Redact account numbers in anything you share.
10. **Check the date of any tutorial** and whether the services it uses still exist.

## 11. Knowledge check

Answers in `exercises/L04_answers.md`.

1. **(Multiple choice)** What should you do first after creating a new cloud account?
   a) create a large VM to test it  b) enable MFA on the owner identity  c) share the owner password with a colleague  d) create access keys for the owner

2. **(Conceptual)** Why is a budget alert not the same as a spending cap? Give two reasons a budget may fail to prevent a large bill.

3. **(Scenario)** Your CLI identity check prints an identity ending in `:root`. What does this mean, why is it a problem, and what do you do?

4. **(Conceptual)** Match each to the provider's top-level container: AWS, Azure, Google Cloud, with the terms account, subscription and project.

5. **(Scenario)** A learner lists VMs with the CLI and sees none, although they created one yesterday. Give three things to check, in order.

6. **(Conceptual)** Compare a credit-based plan, a time-limited trial with 12 months of included services, and an always-free allowance in terms of what happens when each ends.

7. **(Practical)** Write the four tags every resource in the Brewbase learning account should carry and give a valid example value for each.

8. **(Scenario)** A tutorial from 2021 begins "open the Cloud9 environment in your free sandbox". Explain why this may fail today and what to do.

9. **(Practical)** Run your provider's identity check command (or read the sample output in the lab walkthrough) and state which identity, account or subscription and region it reports.

## 12. Practical assignment

**Scenario.** The owner of Brewbase wants a safe learning account before she lets her engineers touch a provider.

Complete **C16-LAB04** and submit an **evidence file** (`evidence.txt`) that shows, without screenshots and with identifiers redacted:

1. A statement that MFA is enabled on the owner identity (the method used and where recovery codes are kept, not the codes).
2. The output of the CLI identity check using a **non-owner** identity.
3. The output of the CLI budget listing showing a monthly budget of USD 5 (or your currency's equivalent) and the three thresholds 50, 80 and 100 percent.
4. The tags you will use and the naming convention.
5. A short note: the end date and consequence of your free offer, and your cleanup routine.

**If you do not open an account**, follow the walkthrough in the lab README, using its sample output, and write the same evidence file marked `SAMPLE-WALKTHROUGH` with your own explanation of each step in your words. Both routes are accepted.

**Acceptance:** the evidence file mentions MFA; includes an identity-check output that does not end in root; shows the thresholds 50, 80 and 100; lists four tags and a naming convention; states the end date and consequence of the free offer; and contains no secret (no access key IDs beginning with `AKIA`, no key material). `bash check.sh` passes on it. Hints: `exercises/L04_hints.md`. Reference solution: `exercises/L04_solution.md`.

## 13. Lesson summary

- Providers use different top-level containers: AWS account, Azure tenant and subscription, Google Cloud organisation, billing account and project. Each is a boundary for permissions, billing and cleanup.
- Protect the owner identity with MFA (preferably phishing-resistant), keep recovery methods, never create keys for it, and use a separate identity day to day.
- A budget with alerts at 50, 80 and 100 percent should exist before the first resource. Alerts notify with a delay and do not stop spending; a hard cap needs a spending-limit offer or automation.
- Free offers come as credit plans, trials plus included services and always-free allowances. Terms change (AWS changed for new accounts in July 2025); verify current terms and know the end date.
- The CLI is a client of the API. Verify the identity and region it uses before you create or look for anything.
- Tag and name from day one; clean up with list, delete, verify.
- Retired sandboxes and services (Microsoft Learn sandboxes, AWS Cloud9 for new customers) break old tutorials; check dates.

**Next:** C16-L05 starts the technical modules with cloud virtual machines and cloud-init, using a local VM so that no account is needed.

## 14. Further learning

All optional.

- **AWS Free Tier** (Amazon Web Services): current free plan and credit terms for new accounts. https://aws.amazon.com/free/
- **Azure for Students and Azure free account** (Microsoft): eligibility rules and current credits. https://azure.microsoft.com/en-us/free/students/
- **Google Cloud Free Program** (Google Cloud): free-trial credits and Always Free limits. https://cloud.google.com/free
- **Introduction to FinOps** (FinOps Foundation): cost vocabulary and the habit of looking at your bill (registration required). https://learn.finops.org/introduction-to-finops
