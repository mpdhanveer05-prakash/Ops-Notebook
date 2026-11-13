---
id: C16-L16
course: C16
module: C16-M5
title: "Cloud identity and access management concepts"
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C16-L02]
environment: local
cost: "Free"
tools: ["Bash and Python 3 (standard library only; works on Linux, macOS and Windows Git Bash)", "A text editor that can show JSON", "The provider-neutral policy evaluator shipped with the lab (policy_eval.py)"]
diagrams: [C16-D13]
labs: [C16-LAB16]
deprecations: [DEP-18]
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Cloud identity and access management concepts

## 1. Lesson introduction

A Brewbase engineer is tired of seeing `AccessDenied` during releases. The release script runs as the `orders-api` role, and every few weeks a new feature needs one more permission. One Friday the engineer replaces the role's policy with a single statement: allow every action on every resource. The errors stop. Nobody objects, because the releases work.

Three months later a bug in an image-upload feature lets an attacker make the application fetch an internal address, and the application's credentials, which can now do anything, are returned in the response. The attacker deletes the backups. The wildcard did not cause the bug, but it decided how bad the bug could become.

This lesson is about the system that decides, for every single request to a cloud service, whether the caller may proceed. That system is called **identity and access management (IAM)**, and in a cloud it is not a side feature: every action on every resource, from starting a VM to reading one object, is an API call that goes through it. If you can read a policy, predict its outcome and write a narrow one, you can run a cloud safely. If you cannot, you will either block your own team or, worse, open the door wide to stop the complaints.

You will learn the vocabulary (principals, policies, roles, guardrails), the evaluation logic that every major provider shares in its core, and the habit of **predicting a decision before running it**. The lab gives you a small offline evaluator written for this course, with its own provider-neutral JSON format, so you can practise without an account, a secret or a bill.

**The problem this lesson solves:** how to decide who or what may do which action on which resource, under which conditions, so that each Brewbase actor has enough permission to work and not one permission more.

## 2. Prerequisites

- C16-L02 completed: you can explain the shared responsibility line, and you know that identity configuration is always the customer's job, whichever service model is used.
- Comfort reading JSON (objects, lists, strings, booleans). If curly braces still look strange, spend ten minutes with any JSON tutorial first.
- Bash and Python 3 for the lab. No cloud account is needed.

**Self-check.** Try these before reading on.

1. Who is responsible for the permissions of a PaaS database that you configured? (Answer: you; the provider secures the platform, but who may access your data is your configuration.)
2. What is the difference between a user name and a password, in terms of what each one proves? (Answer: a name claims an identity; the password is evidence that the claim is true.)
3. Why is a policy written as data (JSON) and not as a script? (Answer: data can be stored, reviewed, versioned, analysed and evaluated by a service without running arbitrary code.)

## 3. Learning objectives

After this lesson you will be able to:

1. Distinguish human identities, groups, roles and workload identities, and choose one for each Brewbase actor.
2. Read and write a JSON access policy with effect, action, resource and condition.
3. Predict the outcome of policy evaluation when identity policies, resource policies and guardrails combine.
4. Explain why temporary credentials and federation are preferred over long-lived keys.

**How you will know:** you can take twelve Brewbase requests, predict allow or deny for each before running anything, and name the statement that decided each one; and you can write three least-privilege policies that pass a test suite.

## 4. Conceptual explanation

### 4.1 Authentication and authorisation are two questions

Every access decision answers two questions in order.

**Authentication** (sometimes written AuthN) asks: *who are you, and can you prove it?* The proof can be a password plus a second factor, a signed token, a certificate, or a short-lived credential issued to a program. The result is a verified **identity**.

**Authorisation** (AuthZ) asks: *given that identity, may it do this action on this resource right now?* The answer comes from policies.

The two fail differently. A failed authentication says "invalid credentials" or "token expired". A failed authorisation says "access denied" while proving that the platform knows exactly who you are. Mixing them up wastes hours: rotating a password does nothing for a missing permission, and adding a permission does nothing for an expired token. Lesson C16-L18 builds a whole method on that split.

### 4.2 Principals: who is asking

A **principal** is anything that can make a request and be recognised. Cloud providers use similar categories with different names.

| Kind | What it is | Brewbase example | Notes |
|---|---|---|---|
| Human user | A person with a login, ideally through single sign-on | A developer, Asha | Few humans should have standing powerful access |
| Group | A named set of humans | `developers`, `operators` | Permissions attach to the group; people join and leave |
| Role | An identity with permissions that is **assumed** temporarily | The `ci-deploy` role used by the pipeline | Whoever may assume it receives short-lived credentials |
| Workload identity | An identity given to a running program (VM, container, function) | `orders-api` on its VM | The platform delivers and rotates the credentials |
| Service account / managed identity | Provider-specific names for non-human identities | The `inventory-api` identity | Names vary by provider; the idea is the same |

The rule of thumb for Brewbase: **people get human identities with MFA and groups; programs get workload identities; automation that must act across boundaries (the CI pipeline) assumes a role with short-lived credentials.** A program should not hold a human's credentials, and a human should not borrow a program's.

### 4.3 Policies: what is allowed

A **policy** is a document that lists statements. Each statement has four ingredients that you will see again and again.

- **Effect:** `Allow` or `Deny`.
- **Action:** the operation, such as `queue:Receive` or `storage:PutObject`. The text before the colon names the service, the text after names the operation. Wildcards (`storage:*`, `db:Delete*`) match many operations.
- **Resource:** what the action is applied to, such as `queue/order-processing` or `bucket/brewbase-backups/*`.
- **Condition:** an optional extra test, for example "only from the corporate network", "only if multi-factor authentication was used", "only if the resource has the tag `team=orders`".

Here is one statement from the lab, in the course's own provider-neutral format:

```json
{"sid": "dev-deploy-prod-mfa", "effect": "Allow",
 "actions": ["deploy:Update"], "resources": ["env/prod"],
 "condition": {"mfa": true}}
```

Read it aloud as a sentence: "Allow the action `deploy:Update` on `env/prod`, but only when the request was authenticated with MFA." The `sid` is just a label so that humans and tools can point at the statement.

Real providers use different field names and operators. AWS writes JSON with `Effect`, `Action`, `Resource` and `Condition`; Azure uses role definitions and role assignments scoped to a level of its hierarchy; Google Cloud binds roles to members on a resource. The ideas map one to one, the spelling does not. Always check the provider's current documentation for exact syntax.

### 4.4 Identity-based and resource-based policies

There are two places a statement can live.

An **identity-based policy** is attached to a principal (or a group or role): "this role may do these things". Read it as *what can this identity do?*

A **resource-based policy** is attached to a resource: "these principals may do these things to me". Read it as *who can use this thing?* Buckets, queues, key stores and secrets commonly have them.

Why both? Identity policies suit "the worker may use the order queue". Resource policies suit statements that belong to the resource itself, such as "nobody may delete objects in the backup bucket, whoever they are", or "this bucket may be read by that partner's identity". A resource policy is also how access crosses an account boundary in some providers.

### 4.5 Evaluation logic: five rules to memorise

When a request arrives, the provider gathers every statement that might apply and applies logic that is the same in outline everywhere:

1. **Default deny.** If nothing says Allow, the answer is deny (an implicit deny).
2. **An Allow grants.** A matching Allow whose conditions hold permits the request unless something overrides it.
3. **An explicit Deny wins.** One matching Deny, anywhere, beats any number of Allows.
4. **Guardrails set a ceiling.** Organisation-level policies (service control policies in AWS, Azure Policy and deny assignments in Azure, organisation policies in Google Cloud; check each provider's exact meaning) can forbid things that no account-level policy may re-allow.
5. **Conditions are part of the statement.** A statement whose condition is false behaves as if it did not match.

Figure C16-D13 shows the flow. Learn the order, because it is the whole skill: *look for a Deny first, then for the ceiling, then for an Allow, otherwise deny.*

```mermaid
%% C16-D13 Policy evaluation flow with explicit deny
%% Used in: C16-L16. Alt text: A flowchart of one access decision. The request is checked first against every matching Deny statement from guardrails, identity policies and resource policies; any match ends in Deny. If no Deny matches, the guardrails must allow the action when they act as an allow-list; otherwise the result is Deny. Then an Allow in the identity policy or the resource policy, with its conditions true, ends in Allow; if neither exists the default is Deny.
flowchart TD
    R["Request<br/>principal, action, resource, context"] --> D{"Any matching Deny?<br/>guardrail, identity or resource policy<br/>(conditions true)"}
    D -->|"yes"| X1["DENY<br/>explicit deny wins"]
    D -->|"no"| G{"Do guardrails act as<br/>an allow-list?"}
    G -->|"yes, and nothing matches"| X2["DENY<br/>outside the guardrail ceiling"]
    G -->|"no, or one matches"| A{"Allow in the identity policy<br/>OR in the resource policy,<br/>with conditions true?"}
    A -->|"yes"| OK["ALLOW"]
    A -->|"no"| X3["DENY<br/>implicit default deny"]
```

*Figure C16-D13. Policy evaluation flow with explicit deny.*

1. The request carries a principal, an action, a resource and a context (source address, whether MFA was used, tags and so on).
2. The evaluator looks for any matching Deny, from any layer; a match ends the decision as an explicit deny.
3. If the organisation's guardrails are written as an allow-list, the request must fall inside it; otherwise it is denied.
4. An Allow in the identity policy or in the resource policy, with its conditions true, grants the request.
5. If nothing granted it, the default deny applies.

Alt text: a flowchart of one access decision. Any matching Deny ends in Deny; then the guardrail ceiling is checked; then an identity or resource Allow with true conditions ends in Allow; otherwise the default is Deny.

**What the lab model simplifies.** Real providers differ in several details: some add permission boundaries or session policies that must also allow the action, some treat cross-account access differently from same-account access, and all have more condition operators and more policy layers. The lab model keeps the shared core so that you can reason about it; it is a teaching model, not a replica of any provider's engine.

### 4.6 RBAC, ABAC and conditions

**Role-based access control (RBAC)** grants permissions by job: everyone in `operators` gets the operator permissions. It is easy to explain and audit, and it is the default model in every provider.

**Attribute-based access control (ABAC)** grants permissions by matching attributes (tags) on the principal and the resource: "a principal may read any secret whose `team` tag equals the principal's own `team` tag". One statement then covers many resources, and a new resource is covered the moment it is tagged correctly. The price is that tags become security controls: if anyone can edit a tag, anyone can grant themselves access. ABAC needs tight control over who may change tags.

Conditions are the mechanism for both, and for context rules such as these:

| Condition idea | Example Brewbase rule | Notes |
|---|---|---|
| Source network | Developers may read databases only from the corporate VPN range | Easy to bypass if the range is too wide |
| MFA present | Production deploys require MFA | A pipeline cannot present MFA; give it a different, narrower path |
| Tags | Operators may restart only instances tagged `env=staging` | The tag is only as trustworthy as who can set it |
| Time of day | Support staff may read orders only during shifts | Useful, but clock and time-zone mistakes are common |

### 4.7 Least privilege, and how to get there

**Least privilege** means giving each principal the permissions its task needs and nothing more, in both actions and resources. The practical way to reach it:

1. **Start narrow.** Write the policy for the known actions. Missing permissions show up as denials in testing, which is cheap.
2. **Widen deliberately.** Each addition is one action on one resource, with a note on why.
3. **Use access analysis.** Providers offer tools that report which permissions a principal actually used over a period, and can draft a policy from the audit log (AWS Access Analyzer and IAM last-accessed data, Azure access reviews and Entra permissions management, Google Cloud's IAM Recommender are examples; the names and features change, so check current documentation). Trim what was never used.
4. **Test denials too.** A test suite that only checks "allowed" cases cannot tell a narrow policy from a wildcard. Include "must deny" cases, as the lab does.

The opposite habit, widening until errors stop, is exactly the story in section 1. A wildcard Allow on all actions and all resources is the **most expensive single line of JSON** in a cloud account.

### 4.8 Temporary credentials, role assumption and federation

A long-lived access key is a password for a program: it never expires, it is copied into files, laptops and chat messages, and nobody knows where all the copies are. Leaked keys in public code repositories are a well-known cause of cloud compromises, which is why scanners look for them.

The alternative is **temporary credentials**: a principal that is allowed to **assume a role** asks the platform's token service and receives credentials that expire (typically minutes to hours; the limits are provider settings you should check). Workloads on a VM or container receive them automatically from the platform, so no secret is stored on disk.

**Federation** extends this to people and pipelines that live outside the cloud account. A trusted external identity provider (your company's single sign-on, or a CI system) vouches for the caller using a standard protocol, **SAML** or **OpenID Connect (OIDC)**, and the cloud exchanges that proof for temporary credentials. The practical effect for Brewbase: developers sign in once with their company identity and MFA; the CI pipeline proves "I am the build of repository X on branch main" with a short-lived signed token, and receives credentials that are valid for the deploy and then expire. There is no key to leak. Depth on federation and OIDC is in C20; here you need the principle: **prefer credentials that expire on their own and are issued on proof, over keys that live forever.**

### 4.9 The resource hierarchy

Providers group resources in a tree so that policies can be applied high up and inherited.

| Level | AWS | Azure | Google Cloud |
|---|---|---|---|
| Top | Organization | Tenant root / management group | Organization |
| Grouping | Organizational units (OUs) | Management groups | Folders |
| Billing and isolation unit | Account | Subscription | Project |
| Inside | Resources | Resource groups, resources | Resources |

A guardrail at the top (for example "no resource outside two approved regions") applies to everything below it. Permissions granted at a folder or management group apply to every project beneath, which is convenient and dangerous in equal measure, so grant at the lowest level that works. The names and exact semantics above are a simplified comparison; verify in current provider documentation.

**What changed (DEP-18).** If you meet older tutorials that mention "Azure Active Directory" or "Azure AD", the service was renamed **Microsoft Entra ID** in 2023; the old PowerShell modules for it were retired, and Microsoft Graph is the current interface. The concepts in this lesson are unchanged.

## 5. Architecture and working principles

### 5.1 The Brewbase actors and their identities

Before writing any policy, list who acts in the system. For Brewbase on a cloud:

| Actor | Identity type | What it needs (in words) |
|---|---|---|
| Asha, developer | Human user in group `developers`, MFA required | Read databases from the VPN; deploy to staging; deploy to production only with MFA |
| Operations on-call | Human users in group `operators` | Restart services; read logs; no direct data access |
| `orders-api` | Workload identity | Send to the order queue; read and write the orders database |
| `worker` | Workload identity | Receive and delete from the order queue; read and write order status |
| `inventory-api` | Workload identity | Read and write its own database; read its own secret |
| CI pipeline | Role assumed through federation | Push the `orders-api` image; update staging; never touch data |
| Backup job | Workload identity | Write dumps to the backup bucket; never delete them |

Look at the right-hand column: each row is short. If a row in your own design needs a paragraph, the actor is probably two actors with different needs.

### 5.2 One request, step by step

Take request 5 from the lab: developer Asha tries to read the orders database from the address `203.0.113.9`, which is outside the corporate network.

1. **Collect.** The evaluator gathers guardrail statements, Asha's identity statements, and the resource policy for `db/orders` (there is none).
2. **Deny scan.** The guardrail `G-NO-DB-DELETE` denies only `db:Delete*` and `db:Drop*`, so it does not match `db:Read`. No Deny matches.
3. **Ceiling.** The guardrail `G-ALLOW-ALL-SERVICES` allows everything, so the ceiling is satisfied.
4. **Allow scan.** The statement `dev-read-from-vpn` matches the action and resource, but its condition `source_ip_in 10.0.0.0/8` is false for `203.0.113.9`. A statement with a false condition does not count.
5. **Default.** Nothing allows, so the answer is an implicit deny.

Notice that the evaluator can also report a **near miss**: a statement that matched on action and resource but failed on a condition. That report is the quickest route from "denied" to "why", and it is the heart of C16-L18.

### 5.3 Why the guardrail beats the developer's own allow

Request 4 is Asha deleting the orders database. Her identity policy contains `dev-delete-db`, an Allow for `db:Delete*` on every database. Without a guardrail she could do it. The organisation guardrail `G-NO-DB-DELETE` is a Deny that applies unless the principal carries a break-glass tag. Rule 3 says an explicit Deny wins, so the request is denied, and no change inside the account can lift it. That is the point of guardrails: they protect the organisation from mistakes made at lower levels, including the over-generous `dev-delete-db`. (The right fix for that statement is still to delete it; a guardrail is a safety net, not a licence to write bad policies.)

### 5.4 Reading all twelve lab requests

These are the lab's twelve requests with the outcomes the evaluator gives. In the lab you predict them first; treat this table as the answer you will check yourself against only after you have tried.

| # | Request | Result | Deciding statement |
|---|---|---|---|
| 1 | worker receives from the order queue | Allow | `worker-queue` (identity) |
| 2 | worker sends to the order queue | Deny | none: implicit deny |
| 3 | orders-api sends to the order queue | Allow | `api-queue-send` |
| 4 | Asha deletes the orders database | Deny | `G-NO-DB-DELETE` (guardrail deny) |
| 5 | Asha reads orders from `203.0.113.9` | Deny | condition of `dev-read-from-vpn` fails |
| 6 | Asha reads orders from `10.1.2.3` | Allow | `dev-read-from-vpn` |
| 7 | CI pushes the `orders-api` image | Allow | `ci-push` |
| 8 | Asha deploys to production without MFA | Deny | condition of `dev-deploy-prod-mfa` fails |
| 9 | Asha deploys to production with MFA | Allow | `dev-deploy-prod-mfa` |
| 10 | backup job uploads a dump | Allow | `backup-bucket-all` |
| 11 | backup job deletes an old dump | Deny | `backups-immutable` (resource policy deny) |
| 12 | web front end reads a menu image | Allow | `web-reads-images` (resource policy allow) |

Two patterns to notice. Requests 11 and 4 are denied even though an Allow exists: that is "explicit deny wins" in two different layers. Request 12 is allowed with no identity policy at all: the resource policy alone was enough (in this model, which matches the common same-account behaviour; cross-account access differs by provider).

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named companies.

**The wildcard that stayed.** A team grants `*:*` to a deployment role "temporarily" during a migration. The migration ends, the ticket closes, and the policy stays for two years because nothing fails. A later audit finds it, and removing it takes three weeks because nobody knows what the role legitimately uses. Lesson: put an expiry date and an owner on every broad grant, and use access analysis to build the replacement before removing the wildcard.

**The key in the repository.** A developer commits a file containing a long-lived access key to a public repository. Automated scanners find such keys quickly, and an attacker launches expensive compute in the account. The fix is not "be more careful"; it is to have no long-lived keys to commit (workload identities and federation), plus a scanning step that blocks commits containing key patterns.

**The partner bucket.** Brewbase wants a delivery partner to read a daily CSV. An identity policy would mean creating a Brewbase identity for the partner. A resource policy on one bucket prefix, allowing the partner's identity read access, expresses exactly the intent and nothing else. Lesson: choose the policy type that matches the sentence you would say aloud.

**The tag that opened everything.** A team adopts ABAC: operators may restart any instance tagged `env=staging`. A well-meaning developer with permission to edit tags re-labels a production instance as staging to "test something quickly", and an operator restarts it during peak trade. Lesson: control who may edit the tags that policies depend on, and add a guardrail on the tag itself.

## 7. Technical demonstration

The commands below use the lab's evaluator, which needs only Python 3. They are for Linux, macOS and Windows Git Bash; where your interpreter is called `python`, use that instead of `python3`. The outputs shown were produced by running the lab files; the exact spacing may differ slightly on your machine.

### 7.1 Ask the evaluator one question

After `bash setup.sh` the lab folder `~/c16-lab16` holds `policy_eval.py`, `policies/brewbase.json` and `requests_12.json`. Ask about request 5, Asha reading from outside the corporate range:

```bash
cd ~/c16-lab16
python3 policy_eval.py --policies policies/brewbase.json \
  --request '{"principal":"user/dev-asha","action":"db:Read","resource":"db/orders","context":{"source_ip":"203.0.113.9"}}'
```

Expected output:

```text
DENY  user/dev-asha db:Read db/orders  [implicit deny: no statement allows this (an allow exists but its condition failed); -]
        near miss: identity:user/dev-asha:dev-read-from-vpn failed ['source_ip_in']
```

Flags: `--policies FILE` loads a policy document (repeat the flag to combine several, for example guardrails plus account policies); `--request JSON` evaluates one request; `--requests FILE` evaluates a list; `--tests FILE` compares decisions with expected results and exits non-zero on any mismatch; `--json` prints machine-readable output. The line says *what* the decision was; the `near miss` line says *which statement almost allowed it and why not*.

### 7.2 An explicit deny beats an allow

```bash
python3 policy_eval.py --policies policies/brewbase.json \
  --request '{"principal":"user/dev-asha","action":"db:Delete","resource":"db/orders","context":{"source_ip":"10.1.2.3"}}'
```

```text
DENY  user/dev-asha db:Delete db/orders  [explicit deny in guardrail; guardrail:G-NO-DB-DELETE:G-NO-DB-DELETE]
```

Asha's own policy `dev-delete-db` allows `db:Delete*`, yet the answer is deny: the guardrail's Deny matched first in the logic, and the explicit deny wins.

### 7.3 Run all twelve

```bash
python3 policy_eval.py --policies policies/brewbase.json --requests requests_12.json
```

```text
  1 ALLOW role/worker queue:Receive queue/order-processing  [allowed by identity policy; identity:role/worker:worker-queue]
  2 DENY  role/worker queue:Send queue/order-processing  [implicit deny: no statement allows this; -]
  3 ALLOW role/orders-api queue:Send queue/order-processing  [allowed by identity policy; identity:role/orders-api:api-queue-send]
  ...
 11 DENY  role/backup-job storage:DeleteObject bucket/brewbase-backups/2026-01-01.dump  [explicit deny in resource; resource:bucket/brewbase-backups:backups-immutable]
 12 ALLOW role/web-frontend storage:GetObject bucket/brewbase-menu-images/latte.png  [allowed by resource policy; resource:bucket/brewbase-menu-images:web-reads-images]
```

(Rows 4 to 10 are elided here; the full output matches the table in section 5.4. In the lab you must have written your own predictions before you run this.)

### 7.4 A test suite catches both too much and too little

A policy is code, so test it. The lab ships `tests/new_roles_tests.json` with fourteen cases for three roles you will write. Before you write anything, run it with an empty policy to see what "all denied" looks like:

```bash
echo '{"identity_policies":{}}' > policies/empty.json
python3 policy_eval.py --policies policies/brewbase.json --policies policies/empty.json --tests tests/new_roles_tests.json
```

```text
FAIL reporting reads orders: expected Allow, got Deny (implicit deny: no statement allows this)
FAIL reporting reads report files: expected Allow, got Deny (implicit deny: no statement allows this)
PASS reporting cannot write orders: expected Deny, got Deny (implicit deny: no statement allows this)
...
```

The "must allow" cases fail (the role has nothing yet) and the "must deny" cases already pass (default deny). When you write the policies, you are done only when **both** kinds pass. Granting a wildcard would make every "allow" case pass and break every "must deny" case, which is exactly why those cases exist.

### 7.5 Common errors in this demonstration

| Symptom | Cause | Fix |
|---|---|---|
| `python3: command not found` or a Microsoft Store message (Windows) | The interpreter is called `python`, or the Store alias is intercepting | Use `python`, or set `PYTHON=python` for the lab scripts |
| `json.decoder.JSONDecodeError` | Single quotes or trailing commas in a JSON file, or shell quoting broke the `--request` text | JSON needs double quotes and no trailing commas; in Git Bash wrap the whole argument in single quotes |
| A statement never matches | A typo in a resource name (`queue/orders-processing` instead of `queue/order-processing`) | Wildcards and literals must match exactly; compare character by character |

## 8. Hands-on lab

**Lab C16-LAB16: Predict and verify policy decisions** (about 90 minutes, `full` automation: runs offline with Bash and Python 3).

1. Run `bash setup.sh` to create `~/c16-lab16` with the evaluator, the Brewbase policy set and `requests_12.json`.
2. **Predict first.** Read `policies/brewbase.json` and the twelve requests. Write `predictions.txt` with twelve lines in the form `1 Allow`, `2 Deny` and so on, before running the evaluator.
3. Run the evaluator, compare, and write `explanations.md` with one line per request, `R1: ...` to `R12: ...`, naming the deciding statement. For every mismatch between prediction and result, say which rule you forgot.
4. Write `policies/new_roles.json` with least-privilege policies for `role/reporting`, `role/inventory-api` and `role/log-shipper` (requirements are in the README), with no wildcard actions or resources, so that all fourteen tests pass.
5. Run `bash check.sh`. It fails at the start and passes at the end. Run `bash cleanup.sh` afterwards.

Full instructions, expected output and cleanup are in `labs/LAB16_Predict_And_Verify_Policy_Decisions/README.md`. The lab needs no account and no secret, and costs nothing.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Fixing `AccessDenied` with `Action: *` and `Resource: *` | It is the fastest way to make errors stop | Read the denial, find the missing action and resource, add exactly those |
| Believing "I have an Allow, so it must work" | An explicit Deny, a guardrail or a failed condition overrides it | Walk the five rules in order; ask for near misses |
| Thinking order of statements matters | Some firewalls are order-based; IAM evaluation is not | The whole set is evaluated; a Deny anywhere wins |
| Granting to individual users, not groups or roles | It feels quicker | Attach permissions to groups and roles; people change, jobs do not |
| Long-lived keys in files, images or repositories | Keys are easy to create and copy | Use workload identities and federation; scan for keys |
| Confusing authentication and authorisation | Both end in a rejected request | Expired token or bad password: AuthN. Known identity, forbidden action: AuthZ |
| Testing only the allow cases | The wildcard passes every allow test | Write must-deny tests and run them in CI |
| Using ABAC with editable tags | The tag is now the control | Restrict who can change tags, or guard them with a Deny |
| Assuming the lab behaves exactly like a real provider | It is a simplified teaching model | Treat provider documentation as the authority for exact semantics |

## 10. Best practices

- **One identity per actor**, named for what it does. Never share a human login or a workload identity between different services.
- **Humans: single sign-on, MFA, groups.** Few standing administrators; elevated access that is requested, time-limited and logged.
- **Programs: workload identities.** No keys in code, images, environment files or repositories.
- **Predict before you run.** Write down the expected decision and the deciding statement; the mismatches are where you learn.
- **Start narrow, widen on evidence,** and use access analysis to remove permissions that are never used.
- **Keep Deny statements rare and meaningful:** guardrails for organisation rules, resource policies for properties of the resource (immutable backups).
- **Test policies like code:** version them, review them, run must-allow and must-deny cases in the pipeline.
- **Give every broad grant an owner and an expiry date.**
- **Know where the real behaviour is documented:** provider documentation, and the provider's policy simulator, are the authority; a teaching model is not.

## 11. Knowledge check

Answers are in `exercises/L16_answers.md`.

1. **Multiple choice.** A request is rejected and the message names the principal clearly, saying it "is not authorised to perform" the action. Which problem is this? (a) Authentication: the password is wrong. (b) Authorisation: policies do not allow the action. (c) Network: the API endpoint is unreachable. (d) Expired certificate on the provider side.
2. **Multiple choice.** A role has an Allow for `storage:*` on a bucket, and the bucket's resource policy has a matching explicit Deny for `storage:DeleteObject*`. The role calls `storage:DeleteObject`. The result is: (a) Allow, because the identity policy is more specific. (b) Allow, because the account owner always wins. (c) Deny, because an explicit deny beats any allow. (d) Undefined; the provider picks at random.
3. **Conceptual.** Explain the difference between an identity-based policy and a resource-based policy, and give one Brewbase example where the resource-based policy is the better fit.
4. **Scenario.** The statement `{"effect":"Allow","actions":["deploy:Update"],"resources":["env/prod"],"condition":{"mfa":true}}` is attached to the CI pipeline's role, and production deploys from the pipeline now fail with an access denial. Name the likely cause and a better design than removing the condition.
5. **Scenario.** The organisation guardrail contains `Allow *` on `*` and a Deny for `db:Delete*` unless a break-glass tag is present. A developer's own policy allows `db:Delete*`. What happens when the developer deletes a database, and why? What should be done with the developer's own statement?
6. **Practical.** Write one JSON statement that allows the `log-shipper` role to put objects only under `bucket/brewbase-logs/` and nothing else, in the lab's format.
7. **Conceptual.** Why are temporary credentials safer than long-lived keys? Name two properties and one thing that federation adds.
8. **Scenario.** A team proposes ABAC: "any principal may read any secret whose `team` tag equals the principal's `team` tag". Name one benefit, and one new risk you would demand a control for.

## 12. Practical assignment

**Assignment: an access design for Brewbase, tested.**

1. Using the actor table in section 5.1 as a starting point, write `actors.md`: for each of seven actors, the identity type, the groups or roles, and one sentence per permission it needs.
2. Write `policies/mine.json` in the lab format with one narrow policy per workload actor (`orders-api`, `worker`, `inventory-api`, `backup-job`) and one resource policy that makes the backup bucket immutable.
3. Write `tests/mine_tests.json` with at least twelve cases, at least six of them "must deny", including one explicit deny, one failed condition and one cross-service attempt (for example `worker` reading a secret).
4. Run the evaluator in `--tests` mode until all tests pass.

**Acceptance criteria (testable):**

- `actors.md` covers all seven actors and every identity type has a reason.
- No statement in `mine.json` has `"*"` as an action or as a resource (a trailing wildcard inside a name, such as `bucket/brewbase-logs/*`, is allowed).
- The test file has at least twelve cases with at least six "must deny", and `--tests` exits 0.
- One test demonstrates that an explicit Deny beats an Allow.
- No real credentials, keys or account numbers appear in any file.

Hints are in `exercises/L16_hints.md`; the reference solution is in `exercises/L16_solution.md`.

## 13. Lesson summary

- Authentication proves who you are; authorisation decides what you may do. They fail differently and are fixed differently.
- Principals: human users and groups, roles that are assumed temporarily, and workload identities for programs.
- A policy statement has effect, action, resource and optional condition. Identity policies say what an identity may do; resource policies say who may use a resource.
- Evaluation: default deny; an Allow grants; an explicit Deny wins; guardrails set a ceiling; a false condition means the statement does not apply.
- RBAC grants by job; ABAC grants by matching attributes, which makes tags security-critical.
- Least privilege means starting narrow, widening on evidence, trimming with access analysis and testing denials as well as allows.
- Temporary credentials, role assumption and federation (SAML, OIDC) are preferred to long-lived keys because they expire and are issued on proof.
- Guardrails apply high in the resource hierarchy and cannot be overridden below; grant permissions at the lowest level that works.

## 14. Further learning

Optional. This lesson is complete without these.

- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the security pillar includes identity and access management best practices.
- [Azure Well-Architected Framework](https://learn.microsoft.com/en-us/azure/well-architected/) (Microsoft): security guidance on identity and access, including role assignment and least privilege.
- [NIST SP 800-207: Zero Trust Architecture](https://csrc.nist.gov/pubs/sp/800/207/final) (NIST): the definition of zero trust that explains why identity, not network location, is the control point.
