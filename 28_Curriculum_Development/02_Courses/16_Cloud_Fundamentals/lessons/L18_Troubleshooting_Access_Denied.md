---
id: C16-L18
course: C16
module: C16-M5
title: "Troubleshooting: access denied"
level: intermediate
type: hands-on
estimated_minutes: 90
prerequisites: [C16-L16]
environment: local
cost: "Free"
tools: ["Bash and Python 3 (standard library only; works on Linux, macOS and Windows Git Bash)", "The provider-neutral policy evaluator shipped with the lab (policy_eval.py)", "A text editor"]
diagrams: []
labs: [C16-LAB18]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Troubleshooting: access denied

## 1. Lesson introduction

Monday morning, 09:10. Five Brewbase operations are failing at once. The worker cannot receive orders from the queue. The orders API cannot write to its database. The nightly backup job could not upload. The orders API also cannot send to the queue from its new subnet, and the deploy pipeline cannot update production. Every error says some version of "access denied", and every engineer has a theory: someone changed a policy, the migration freeze is still on, the new region rule is broken.

The worst reaction is the one from C16-L16: grant `*` and move on. It silences all five errors and quietly removes the protection that the policies existed to give. The right reaction is a **method** that takes a denial, asks four precise questions, finds the one statement that decided the outcome, and fixes exactly that, without widening anything else.

This lesson gives you that method. You will learn to distinguish the five root causes of a denial (a missing allow, an explicit deny, an organisation guardrail, a resource policy, a failed condition), to read the error messages that AWS, Azure and Google Cloud produce and pull out the fields that matter, and to prove a fix with tests that check both that the broken requests now work and that the things which must stay forbidden still are. The lab recreates the five failures offline, using the evaluator from C16-L16.

**The problem this lesson solves:** a request is denied and the message is vague; you need a repeatable way to find which policy decided it and to fix it with the smallest safe change.

## 2. Prerequisites

- C16-L16 completed: you know principals, identity and resource policies, the five evaluation rules, guardrails and conditions, and you have used the lab's `policy_eval.py`.
- Bash and Python 3 for the lab. No cloud account is needed.

**Self-check.** Try these before reading on.

1. If an identity policy allows an action and a resource policy explicitly denies it, what is the outcome? (Answer: deny; an explicit deny wins.)
2. A statement allows `deploy:Update` only when MFA is present, and the request has no MFA. Does the statement "match"? (Answer: no; a statement with a false condition behaves as if it were not there, so the result is an implicit deny unless something else allows.)
3. Name the order of evaluation. (Answer: a matching Deny first, then the guardrail ceiling, then an Allow, otherwise the default deny.)

## 3. Learning objectives

After this lesson you will be able to:

1. Diagnose an access denial by identifying the principal, action, resource and the policy that decided it.
2. Distinguish missing allow, explicit deny, guardrail deny, resource-policy deny and condition failure.
3. Read the access-denied error formats of AWS, Azure and Google Cloud and extract the useful fields.

**How you will know:** you can take five failing requests and a policy set, name the deciding statement and root-cause category for each, fix each with a narrow change, and show that the five requests pass while twelve "must stay denied" tests still deny.

## 4. Conceptual explanation

### 4.1 The four questions

Every denial can be reduced to four questions. Ask them in this order before you touch a policy.

1. **Who?** The exact principal that made the request. Not "the app", but the identity the platform saw: which role, which user, which service account. A frequent surprise is that the request ran under a different identity than you assumed (a laptop profile, a different role after an assume-role, a default identity of the VM).
2. **What action?** The exact operation name the service checked, for example `queue:Receive` and not "read the queue". Some user-visible operations need several actions behind the scenes.
3. **On what?** The exact resource: its name or identifier, its account or project, its region. A typo or a different environment (`prod` instead of `staging`) is a classic cause.
4. **Under what conditions?** The request context: source address, whether MFA was present, the time, the tags on the principal and the resource, the region.

Write the four answers down. In most incidents, doing this honestly shows the cause before you read a single policy: the pipeline is running as the wrong role, or the resource name has a typo.

### 4.2 The five root causes

Given the four answers, the denial is one of five things. The lab trains you to tell them apart, and the evaluator's output makes each recognisable.

| # | Root cause | Evidence | Typical fix |
|---|---|---|---|
| 1 | **Missing allow** (implicit deny) | No statement matches the principal, action and resource; no near miss | Add the one missing action on the one resource, or correct the typo that stops an existing statement from matching |
| 2 | **Explicit deny in an identity policy** | A matching Deny statement with this principal attached | Narrow or remove the Deny; do not add more Allows (they cannot beat it) |
| 3 | **Guardrail deny** (organisation level) | The deciding statement is at the guardrail layer, not in the account | Change the request (region, tag, service) to comply, or ask the guardrail's owner; account admins cannot override it |
| 4 | **Resource-policy deny** | A Deny on the resource itself | Edit the resource policy (the bucket, queue or key), keeping its intent |
| 5 | **Condition failure** | An Allow exists and matches action and resource, but its condition is false for this request (the near miss) | Satisfy the condition (use MFA, call from the right network) or correct a stale condition value |

Notice how the fixes differ. Cause 1 needs an Allow. Causes 2, 3 and 4 need a **removal or narrowing of a Deny** (or a change in the request), and adding an Allow does nothing. Cause 5 needs the condition to become true. The most common wasted hour in IAM troubleshooting is adding Allows to fix a Deny.

### 4.3 Missing allow versus explicit deny

These two look identical to the caller: both are "access denied". They are opposites in the policy. A **missing allow** means nothing grants the request; granting it fixes it. An **explicit deny** means something forbids the request on purpose (or by a stale rule), and no Allow can fix it. How to tell them apart:

- Providers increasingly say which it is in the message. AWS's current messages for IAM-authorised calls state the reason class, for example "because no identity-based policy allows the ... action", or "with an explicit deny in a service control policy" (check the exact wording, which has changed over time and differs by service).
- Evaluators and simulators show the deciding statement. If a Deny is named, that is it. If no statement is named and no near miss exists, it is a missing allow.
- Policy simulators are the tool of choice: you supply the principal, action and resource, and the simulator lists the matching statements (AWS IAM Policy Simulator, Google Cloud's Policy Troubleshooter, Azure's role-assignment and Activity Log views; names and features change, check current documentation).

### 4.4 Guardrails override account permissions

Organisation guardrails (service control policies, Azure Policy and deny assignments, organisation policies; see C16-L16) are written by the people who own the organisation and apply to every account below. When they deny a request, nothing inside the account can help: the account's administrator cannot add an Allow that beats them. The correct moves are to **change the request** so it complies (for example run the job in an approved region) or **ask the guardrail's owner** for an exception through the proper process. The lab makes this concrete: the guardrail file is read-only and the check fails if you edit it.

Recognising a guardrail denial quickly saves hours, because you stop searching the account's policies. Clues: the message mentions an organisation, a service control policy, an organisation policy, a policy assignment, or "request is prohibited by organization's policy"; the denial affects many identities at once, including administrators; and the same action works in another account or region.

### 4.5 Resource policies

Buckets, queues, key stores and secrets can carry their own policies. A Deny there applies to *every* caller who matches it, whatever their identity policies say. Typical Brewbase examples: "queue operations only from the application network", "no deletion in the backup bucket". When an identity that clearly has permission is still denied, inspect the **resource's** policy for a Deny, and check its conditions: network ranges are the usual culprit after a subnet or address change.

Also remember the opposite effect: a resource policy Allow can grant access with no identity policy at all, which is a reason an unexpected principal can succeed. When a denial appears, read the policy from the resource's side as well as the identity's side.

### 4.6 Conditions

A condition that fails is subtle because the Allow *looks* right in the policy text. The usual conditions and their failure modes:

| Condition | Typical failure |
|---|---|
| MFA present | A pipeline or script cannot supply MFA; or the session was created without it |
| Source network | A new subnet, VPN range or NAT address is not in the list; the traffic leaves through a different address than expected |
| Tags | The resource or the principal is missing the tag, or the tag value differs in case or spelling |
| Time | Time zone confusion; a window that closed an hour ago |
| Region | The job runs in a region the policy or guardrail does not list |

The diagnostic habit: look for the **near miss**, the statement that matched action and resource but failed a condition, and compare the request context with the condition, value by value.

### 4.7 Provider error formats

Each provider reports denial differently. The wording changes over time and between services, so treat these as shapes to recognise, not as strings to match in code, and check the current documentation.

| Provider | Typical name | What the message usually contains | Where to look next |
|---|---|---|---|
| AWS | `AccessDenied`, `AccessDeniedException`, `UnauthorizedOperation`, `403 Forbidden` | The calling principal (an ARN), the action, often the resource, and in newer messages the reason class (no identity-based policy allows it, an explicit deny in a named policy type). Some services return an encoded authorisation message | CloudTrail event for the failed call; IAM Policy Simulator; `aws sts get-caller-identity` to confirm who you are; `aws sts decode-authorization-message` for encoded messages (needs permission) |
| Azure | `AuthorizationFailed`, `AuthorizationPermissionMismatch` (storage), `RequestDisallowedByPolicy` | The client and object id, the action (`Microsoft.Compute/virtualMachines/write`), the scope (subscription, resource group, resource) and a hint that recently granted access may need a refreshed token. A policy denial names the policy assignment | `az account show` (who am I); `az role assignment list` for the assignee and scope; Activity Log; Azure Policy compliance view |
| Google Cloud | `PERMISSION_DENIED` (HTTP 403) | A permission name (`compute.instances.create`), the resource it was denied on, sometimes the principal. Organisation-policy and VPC Service Controls denials have distinct messages | `gcloud auth list` (who am I); Policy Troubleshooter; `gcloud projects get-iam-policy`; Cloud Audit Logs |

The fields to extract from any of them, in order: **the principal** (is it who you expected?), **the action or permission name** (use it verbatim to search the policies), **the resource and scope** (right environment?), **the reason or policy type** if given (the single most useful field when present), and the **request or event identifier** (for the audit log).

Two more facts worth knowing. First, many services deliberately return a *generic* denial, or even "not found", when you may not know a resource exists, so a missing permission can look like a missing resource. Second, **recently changed permissions can take a short time to take effect** because of caching, and new role assignments or tokens may need a refresh; if everything looks right, wait a minute and retry before rewriting policies.

## 5. Architecture and working principles

### 5.1 The diagnostic procedure

Follow the same steps each time; the order is the point.

1. **Reproduce and record the four answers** (who, action, resource, conditions), from the error and the audit log, not from memory. Confirm the identity with the provider's "who am I" call.
2. **Read the reason.** If the message names a policy type, you already know the category.
3. **Find the deciding statement** with a simulator or evaluator, or by reading in layer order: guardrails, then the principal's identity policies, then the resource's policy.
4. **Classify** it into the five causes of section 4.2.
5. **Choose the smallest fix** that matches the category: add one action (missing allow), narrow or delete a Deny (explicit, resource), change the request or ask the owner (guardrail), satisfy or correct the condition.
6. **Prove it twice.** The original request now succeeds, and the "must stay denied" cases still deny. Only then ship the change.
7. **Record it.** One line in the change log: what was denied, which statement decided it, what changed.

### 5.2 A worked example with the L16 policy set

These four requests use the policy set from C16-L16 (you have it if you did that lab). Each is a different category.

```bash
cd ~/c16-lab16        # or any folder holding policy_eval.py and policies/brewbase.json
python3 policy_eval.py --policies policies/brewbase.json --requests requests_12.json
```

Excerpts of the output:

```text
  2 DENY  role/worker queue:Send queue/order-processing  [implicit deny: no statement allows this; -]
  4 DENY  user/dev-asha db:Delete db/orders  [explicit deny in guardrail; guardrail:G-NO-DB-DELETE:G-NO-DB-DELETE]
  5 DENY  user/dev-asha db:Read db/orders  [implicit deny: no statement allows this (an allow exists but its condition failed); -]
        near miss: identity:user/dev-asha:dev-read-from-vpn failed ['source_ip_in']
 11 DENY  role/backup-job storage:DeleteObject bucket/brewbase-backups/2026-01-01.dump  [explicit deny in resource; resource:bucket/brewbase-backups:backups-immutable]
```

Triage:

- **Request 2, `worker` sends.** "implicit deny", no near miss: a missing allow, category 1. But is it a *problem*? The worker is supposed to receive, not send. The right fix may be no fix: the denial is the design working. Step 1 of the method includes asking whether the request should succeed at all.
- **Request 4, Asha deletes a database.** The deciding layer is `guardrail`: category 3. Nothing in the account can fix it, and nothing should; the right answer is "use the break-glass process or do not delete".
- **Request 5, Asha reads from outside the VPN.** The near-miss line names the statement and the failing condition `source_ip_in`: category 5. The right fix is for Asha to connect through the VPN; editing the condition to include the internet would weaken a deliberate control.
- **Request 11, the backup job deletes an old dump.** Deciding layer `resource`: category 4. The immutability is the intent; the fix, if retention needs to expire old dumps, is a lifecycle rule run by a different, narrowly authorised identity, not an Allow for the backup job.

Look at the lesson in these four: the **correct fix is often not a policy change at all**. A denial is information. Decide whether the request was legitimate before you alter anything.

### 5.3 Fixing without widening

Each fix has a safe shape and an unsafe shape. The lab tests the difference with its twelve must-deny cases.

| Cause | Safe fix | Unsafe fix (breaks a must-deny test or widens access) |
|---|---|---|
| Missing allow | Add the one action on the one resource, or correct the typo | `Action: *` or `Resource: *` |
| Explicit deny (identity) | Narrow the Deny to what it was meant to protect | Delete it without asking why, or add Allows (useless) |
| Guardrail | Change the request to comply; ask the owner for a documented exception | Try to duplicate the permission in the account (it will not work) or disable the guardrail |
| Resource policy | Add the legitimate range or principal to the exception list | Remove the whole Deny, or set the exception to `0.0.0.0/0` |
| Condition | Satisfy it, or update a stale value to the correct narrow one | Delete the condition |

### 5.4 Why a test suite of denials is part of the fix

When you widen a policy to fix a request, you cannot see by eye what else became possible. A suite of **"must deny"** tests makes that visible: each is a request that should be forbidden, with its expected result. After every change, run the original failing requests (expect allow) and the must-deny suite (expect deny). If a must-deny test flips to allow, the fix was too broad, and you find out in seconds rather than in an incident. The same suite then lives in the pipeline and protects the policy from later edits.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named companies.

**The freeze that never lifted.** During a migration a team adds a Deny for database writes on every database. The migration finishes and the Deny stays. Two years later a new service cannot write to its own database. Everyone adds Allows; nothing changes. Someone finally reads the evaluator output, sees the old statement name, and narrows it. Lesson: statements need owners and expiry dates, and an Allow cannot beat a Deny.

**The new subnet.** A resource policy permits queue access only from one address range. A platform change moves the application to a new range, and the application starts failing with access errors although its role has the right permissions. The fix is one line in the resource policy. The investigation took hours because everyone examined role policies. Lesson: when a well-permissioned identity is denied, read the resource's policy and the context (source address).

**The pipeline and the second factor.** A production deploy permission requires MFA. It works for engineers and fails for the pipeline. A tempting fix deletes the condition, making every credential holder able to deploy. A better fix gives the pipeline its own role with a narrower scope, assumed through federation from the build of one repository's main branch (C16-L16, section 4.8), while humans keep the MFA rule.

**The region that did not match.** An organisation guardrail restricts activity to two regions. A script that defaults to another region fails for everyone, including administrators. The cure is changing the script's configuration, not any policy in the account. Lesson: when administrators are denied too, think guardrail.

## 7. Technical demonstration

All commands are for Linux, macOS or Windows Git Bash with Python 3 (use `python` where `python3` is not your interpreter). The outputs come from running the lab files; spacing may differ slightly. The demonstration shows the *tools and the method*; it does not give away the five lab answers.

### 7.1 Set up the broken environment

```bash
bash setup.sh          # from the lab source folder
cd ~/c16-lab18
ls
```

```text
policies  policy_eval.py  requests_failing.json  tests
```

`policies/guardrails.json` is read-only (the organisation owns it); `policies/account.json` is the account's policy set, with faults; `requests_failing.json` lists five operations that fail in production; `tests/must_deny.json` holds twelve requests that must stay forbidden.

### 7.2 Ask the evaluator why each request fails

```bash
python3 policy_eval.py --policies policies/guardrails.json --policies policies/account.json \
  --requests requests_failing.json
```

The evaluator prints one line per request: the number, the decision (`ALLOW` or `DENY`), the principal, action and resource, then in brackets the **reason** and the **deciding statement** (layer, policy, `sid`). For an implicit deny caused by a condition it adds a `near miss` line. Read the reasons as the five categories of section 4.2:

- `implicit deny: no statement allows this` with no near miss: category 1 (missing allow).
- `explicit deny in identity`, `explicit deny in resource`, `explicit deny in guardrail`: categories 2, 4 and 3 respectively; the `sid` names the statement to inspect.
- `an allow exists but its condition failed` plus a near-miss line: category 5, with the failed condition key.

Exit status is `0` here regardless of the decisions (it is an explain mode); only `--tests` exits non-zero on a mismatch.

### 7.3 Run the safety net first

```bash
python3 policy_eval.py --policies policies/guardrails.json --policies policies/account.json --tests tests/must_deny.json
```

```text
PASS worker cannot send to the queue: expected Deny, got Deny (implicit deny: no statement allows this)
...
12/12 tests passed
```

Before you change anything, all twelve pass. That is your baseline.

### 7.4 What an unsafe fix looks like

Suppose someone "fixes" the worker's failed queue operation by appending this statement to `role/worker` in `account.json`:

```json
{"sid": "quick-fix", "effect": "Allow", "actions": ["*"], "resources": ["*"]}
```

The failing request now succeeds:

```text
  1 ALLOW role/worker queue:Receive queue/order-processing  [allowed by identity policy; identity:role/worker:quick-fix]
```

and the safety net catches the damage:

```text
FAIL worker cannot send to the queue: expected Deny, got Allow (allowed by identity policy)
FAIL worker cannot read another queue: expected Deny, got Allow (allowed by identity policy)
10/12 tests passed
```

Two of the twelve tests flip to Allow (the lab's `check.sh` also rejects wildcard grants directly). Undo the change and fix the real cause. This is the argument for must-deny tests in one demonstration: every request you care about is tested before and after.

### 7.5 Reading a provider message (annotated, illustrative)

The following messages are illustrative examples written for this course in the shape these providers use. They are not copied from a live system, identifiers are invented, and the real wording varies by service and over time.

```text
AWS:    An error occurred (AccessDenied) when calling the GetObject operation: User: arn:aws:sts::111122223333:assumed-role/orders-worker/session1
        is not authorized to perform: s3:GetObject on resource: "arn:aws:s3:::example-bucket/file.csv"
        because no identity-based policy allows the s3:GetObject action
Azure:  (AuthorizationFailed) The client 'a1b2...' with object id 'a1b2...' does not have authorization to perform action
        'Microsoft.Storage/storageAccounts/read' over scope '/subscriptions/0000.../resourceGroups/rg-brewbase' or the scope is invalid.
GCP:    PERMISSION_DENIED: Permission 'storage.objects.get' denied on resource (or it may not exist).
```

Fields: AWS names the **principal** (an assumed role and session), the **action**, the **resource** and the **reason class** (no identity-based policy allows it: a missing allow). Azure names the **client and object id**, the **action** and the **scope**, and warns that the scope may be wrong. Google Cloud names the **permission** and the **resource**, and notes that the resource may not exist (the generic form). In each, copy the action or permission name exactly and search for it in your policies.

### 7.6 Common errors in this demonstration

| Symptom | Cause | Fix |
|---|---|---|
| `PermissionError` when editing `guardrails.json` | The file is read-only on purpose | You do not edit guardrails; change the request instead |
| Everything is an implicit deny with no near miss | A typo in a principal, action or resource name, so no statement matches | Compare the names with the keys under `identity_policies` and the `resources` lists, character by character |
| `JSONDecodeError` after editing `account.json` | A trailing comma or single quote | Re-validate with `python3 -m json.tool policies/account.json` |
| Fixed request passes but must-deny tests now fail | The fix was too broad | Narrow the statement to the one action and resource, rerun both checks |

## 8. Hands-on lab

**Lab C16-LAB18: Five denied requests, five root causes** (about 60 minutes, `full` automation: runs offline with Bash and Python 3). It starts from a broken environment.

1. `bash setup.sh` creates `~/c16-lab18` with the read-only guardrails, a faulty `account.json`, the five failing requests and the twelve must-deny tests.
2. Run the evaluator on `requests_failing.json`. For each of the five requests, write the deciding statement and the root cause.
3. Fix `policies/account.json` (and, where the cause is a guardrail, the request) with the **narrowest** change for each, with no wildcard grants. You must not edit `guardrails.json` or change which principal, action or resource a request names.
4. Write `diagnosis.md` with one line per failure, `F1: cause=<label>. <explanation>`, using the labels `missing-allow`, `explicit-deny`, `guardrail`, `resource-policy`, `condition`.
5. `bash check.sh` fails at the start and passes at the end: all five requests allowed, all twelve must-deny tests still deny, guardrails untouched.

Full steps, expected output and cleanup are in `labs/LAB18_Five_Denied_Requests_Five_Root_Causes/README.md`. The lab uses a teaching model of policy evaluation, not a real provider.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Adding Allows to fix an explicit deny | The error says "denied", so the instinct is to allow | Find the Deny; no Allow can beat it |
| Granting a wildcard to make the error disappear | It is the fastest way to green | Fix the one statement; run the must-deny tests |
| Reading only the identity's policies | The denial came from the resource or a guardrail | Read in layer order: guardrails, identity, resource |
| Assuming the identity is who you think | A different profile, role or session is in use | Run the provider's "who am I" call first |
| Editing the guardrail or trying to bypass it | Guardrails seem like obstacles | Change the request or follow the exception process |
| Ignoring the near miss | The Allow "looks right" | Compare each condition with the request context, value by value |
| Retrying immediately after a permission change | Changes can take a moment to propagate, and tokens may be cached | Wait briefly, refresh credentials, retry once before rewriting |
| Treating every denial as a bug | Some denials are the design working | Ask first whether the request should succeed |
| No test for what must stay denied | Allow-only tests pass with a wildcard | Keep a must-deny suite and run it after every change |

## 10. Best practices

- **Ask the four questions first** and write the answers down; confirm the identity with the provider's "who am I" call.
- **Read the reason class** in the message; it names the category in many cases.
- **Use a simulator or evaluator** to find the deciding statement; do not guess.
- **Fix the one statement.** Narrow a Deny, add one action, correct one value; never add a wildcard.
- **Prove both directions:** failing requests now succeed, and the must-deny suite still denies.
- **Respect the layers.** Guardrails belong to the organisation; changes there go through their owner.
- **Check the resource and the context,** not only the identity: source address, region, tags, MFA.
- **Keep an audit trail of the fix:** what was denied, which statement decided it, what changed and why.
- **Put the must-deny suite in the pipeline** so future policy edits are tested the same way.

## 11. Knowledge check

Answers are in `exercises/L18_answers.md`.

1. **Multiple choice.** Which fix works when an identity policy Allow is overridden by an explicit Deny in the same account? (a) Add a second Allow with a wider resource. (b) Narrow or remove the Deny. (c) Add the user to another group. (d) Wait for the Deny to expire.
2. **Multiple choice.** Administrators in every account are denied the same action in one region. Which category is most likely? (a) Missing allow. (b) Condition failure on a user. (c) Guardrail deny. (d) Wrong password.
3. **Conceptual.** List the four questions of the method and say, for each, one way the answer can differ from your assumption.
4. **Scenario.** The orders API is denied on a queue it used yesterday; its role policy is unchanged. The queue's resource policy denies senders outside `10.0.0.0/16`, and the API moved to `10.1.0.0/16` today. Which category, which statement, and what is the narrowest fix?
5. **Scenario.** A role is denied `deploy:Update` on `env/prod`, and the evaluator reports an Allow with `condition: {"mfa": true}` as a near miss. The caller is a CI pipeline. Give two possible fixes and say which you prefer and why.
6. **Practical.** Write the command (any provider, check current documentation) that tells you which identity your terminal is using, and explain why it is step 1.
7. **Conceptual.** Why do you need a "must-deny" test suite as well as tests for the fixed requests? Give an example of a fix it would catch.
8. **Scenario.** An AWS-style message says the principal "is not authorized to perform: s3:PutObject ... with an explicit deny in a service control policy". Name the category and who can change it.

## 12. Practical assignment

**Assignment: diagnose five different denials and write the runbook.**

1. Take the policy set from your C16-L16 assignment (`policies/mine.json`) or the lab's `brewbase.json`. Break it in five **different** ways, one per root cause (missing allow, explicit deny, guardrail deny, resource-policy deny, condition failure), and write five failing requests, one per fault.
2. Write `broken_requests.json` and a `must_deny.json` with at least eight cases.
3. Write `runbook.md`: the seven-step method of section 5.1 in your own words, plus a table mapping each of the five categories to the evaluator evidence and the safe fix.
4. Give your broken set to a colleague (or reset it yourself the next day) and diagnose it with only the runbook; record the time and any step the runbook lacked, then update it.

**Acceptance criteria (testable):**

- The five failing requests fail for five different categories, and the evaluator output names the deciding statement for each.
- After your fixes, all five requests are allowed and all must-deny tests still deny (`--tests` exits 0).
- No fix adds a wildcard action or resource.
- The runbook contains the four questions, the five categories with evidence and safe fix, and a "should this request succeed at all?" step.
- No real credentials, keys or account numbers appear in any file.

Hints are in `exercises/L18_hints.md`; the reference solution is in `exercises/L18_solution.md`.

## 13. Lesson summary

- Ask four questions first: who, what action, on what, under what conditions. Confirm the identity.
- A denial has five root causes: missing allow, explicit deny in an identity policy, guardrail deny, resource-policy deny and condition failure.
- An Allow cannot fix a Deny. Fix a Deny by narrowing or removing it, or by changing the request; fix a missing allow by adding one action on one resource; fix a condition by satisfying or correcting it.
- Guardrails override the account: change the request or ask the owner, never try to work around them.
- Read the resource's policy as well as the identity's; look for the near miss on conditions.
- Provider messages differ (AccessDenied, AuthorizationFailed, PERMISSION_DENIED); extract the principal, action, resource and reason, and use the provider's simulator and audit log.
- Prove each fix twice: the failing request works and the must-deny tests still deny.
- Some denials are the design working; ask whether the request should succeed before changing anything.

## 14. Further learning

Optional. This lesson is complete without these.

- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the security pillar covers permissions management and how to review access.
- [Azure Well-Architected Framework](https://learn.microsoft.com/en-us/azure/well-architected/) (Microsoft): identity and access guidance for troubleshooting authorisation designs.
- [Google Cloud Architecture Center](https://docs.cloud.google.com/architecture) (Google Cloud): reference material on identity, organisation policy and access design.
