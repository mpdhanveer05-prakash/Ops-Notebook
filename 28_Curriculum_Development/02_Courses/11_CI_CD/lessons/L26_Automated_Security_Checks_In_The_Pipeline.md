---
id: C11-L26
course: C11
module: C11-M8
title: Automated security checks in the pipeline
level: intermediate
type: hands-on
estimated_minutes: 180
prerequisites: [C11-L25]
environment: saas-free
cost: "Free on a public GitHub repository (code scanning is free for public repositories); the scanners also run locally."
tools: ["A free GitHub account and a public practice repository", "Gitleaks", "Semgrep Community Edition or Opengrep", "Trivy", "Python 3"]
diagrams: []
labs: [C11-LAB26]
deprecations: [DEP-32, DEP-11a]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Automated security checks in the pipeline

## 1. Lesson introduction

The last lesson secured the pipeline itself. This one uses the pipeline to secure what flows through it. Every pull request is a chance to ask, automatically and in minutes: did someone commit a secret? Does this code contain a known unsafe pattern? Does a dependency have a published vulnerability? Does the image we are about to ship carry one? These checks are cheap to run and expensive to skip, because the same problems found in production cost an incident.

The difficulty is not running the scanners; each is one command. It is deciding **what the pipeline does with the results**. A gate that blocks on every finding is switched off within a week, because the first scan of a real project reports hundreds. A gate that blocks on nothing is theatre. This lesson is about the middle path: checks at the right stage, a written policy about what blocks a release, exceptions that expire, and results that reach developers where they work.

**The problem this lesson solves:** adding secret, dependency, code and image scanning to a pipeline, with an SBOM per image, and a gating policy that blocks the releases that should be blocked and no others.

(Ownership note: this lesson wires the tools into a pipeline. C21 owns what the tools find and how to triage and fix it in depth: secret scanning C21-L04, SAST C21-L05, dependency scanning C21-L09, image scanning C21-L11, SBOMs C21-L14, signing C21-L15.)

## 2. Prerequisites

- C11-L25: least-privilege workflows, pinned actions, why untrusted input matters. The security stage must itself be hardened.
- C11-L04 to C11-L06: a working CI pipeline for `orders-api` and image builds.
- C12-L05 and C12-L17: image layers and image contents.

**Self-check:**

1. What does it mean for a check to be a *gate*? (A failing check stops the pipeline or blocks the merge.)
2. What is a CVE? (A publicly catalogued vulnerability identifier for a specific piece of software.)
3. Why should a secret found in a commit be rotated even if the commit is removed? (It is in the history and clones; assume it was seen.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Add secret scanning, dependency scanning, static analysis and image scanning stages to a pipeline.
2. Generate an SBOM for each image and store it with the artifact.
3. Define gating policy (severity thresholds, fixed-only rules, time-limited exceptions) that blocks releases without blocking everything.
4. Publish findings in SARIF to code scanning and triage the results.

## 4. Conceptual explanation

### 4.1 Four kinds of check, four questions

| Check | Question | What it reads | Typical tools |
|---|---|---|---|
| **Secret scanning** | Is there a credential in the code or its history? | Files and git history | Gitleaks; GitHub secret scanning and push protection |
| **Dependency scanning (SCA)** | Do the libraries we use have known vulnerabilities? | Lock files, manifests, installed packages | `npm audit`, `dotnet list package --vulnerable`, Trivy, OSV-Scanner |
| **Static analysis (SAST)** | Does our own code contain unsafe patterns? | Source code | Semgrep Community Edition, Opengrep, CodeQL |
| **Image scanning** | Does the built image contain vulnerable OS or language packages, or secrets? | The final image layers | Trivy |

They overlap on purpose. Dependency scanning on the lock file catches a vulnerable library before you build; image scanning catches the same library plus operating-system packages from the base image, which the lock file never mentions. Infrastructure-as-code scanning (`trivy config`, which absorbed the older tfsec project) belongs to C13 and C21.

### 4.2 Where each check runs

Cost and speed decide placement. A rule of thumb: **fast checks early and often, slow checks where they matter most.**

| Stage | What runs | Why there |
|---|---|---|
| **Pre-commit** (developer machine) | Gitleaks on staged changes | Cheapest place to stop a secret: before it exists in history |
| **Pull request** | Gitleaks on the diff and history, SAST, dependency scan on lock files, image build and scan | Feedback while the author remembers the change; this is the main gate |
| **Main branch** | The same, plus a full-history scan and an SBOM for the release candidate | The record of what shipped |
| **Release** | Image scan of the exact digest being promoted, SBOM attached, signing (C21-L15) | The artifact that reaches production must itself have been scanned |
| **Scheduled (nightly)** | Rescan of released images and the main branch | New vulnerabilities are published every day against code that has not changed |

The last row is easy to forget. A clean scan today says nothing about next week, so scheduled rescans catch what a build-time scan cannot.

### 4.3 Secret scanning with Gitleaks

Gitleaks matches files and commits against a rule set of credential patterns (cloud keys, tokens, private keys) and high-entropy strings. Recent releases use subcommands: `gitleaks git` scans a repository's history, `gitleaks dir` scans a directory or files, and `gitleaks stdin` reads from a pipe; many older tutorials show `detect` and `protect`, which earlier versions used. Useful options: `--redact` (do not print the secret itself in logs), `--report-format sarif` and `--report-path`, `--baseline-path` (ignore findings already present in a previous report so new leaks fail but old ones are tracked separately), and `--exit-code` (default 1 when leaks are found). Individual false positives can be listed by fingerprint in a `.gitleaksignore` file at the repository root.

What to do when a real secret is found: **rotate it first** (revoke and replace), then clean up. Removing it from the code does not remove it from the history. GitHub's secret scanning and push protection can block the push in the first place and are worth enabling on public repositories.

### 4.4 Dependency scanning

Vulnerability databases map package versions to advisories. Tools differ in the database they use and in how they exit.

- **`npm audit`** checks the lock file against the npm advisory database. `npm audit --audit-level=high` exits non-zero when findings at or above that level exist.
- **`dotnet list package --vulnerable --include-transitive`** lists vulnerable NuGet packages. Its exit status is 0 even when it finds some, so a pipeline must read its output, or use NuGet's build-time audit, which raises warnings (NU1901 to NU1904 for low to critical) that you can turn into errors.
- **Trivy filesystem scan** (`trivy fs`) reads many lock-file formats and reports vulnerabilities with their fixed versions; **OSV-Scanner** does a similar job against the OSV database.

Two concepts decide whether findings are useful. **Direct versus transitive** dependencies: you can upgrade a direct one yourself, but a transitive one comes through another package and may need that package updated. **Fixed versions:** a finding with a published fix is actionable; one with no fix may only be mitigated or accepted.

### 4.5 Static analysis with Semgrep Community Edition or Opengrep

A static analyser matches code against patterns that describe unsafe constructs, such as building a shell command from request input. Semgrep's open-source engine was renamed **Semgrep Community Edition** in late 2024, and its maintained rule collection moved to terms that restrict some uses; the **Opengrep** fork (announced in January 2025) continues the engine under its original open-source licence. Check the licence terms of the rules you use before depending on them in an organisation. The usual commands are the same in both: `semgrep scan --config <rules> --sarif --output semgrep.sarif --error` (the registry pack `p/default` is a common starting point), where `--error` makes findings fail the run. SAST produces false positives and misses; treat its output as review help, tune rules per project, and never read "no findings" as "no vulnerabilities".

### 4.6 Image scanning and SBOMs with Trivy

`trivy image <name>` reads the image's layers, identifies operating-system packages and language dependencies, and reports known vulnerabilities. Options that matter for gating:

- `--severity HIGH,CRITICAL` limits what is reported;
- `--ignore-unfixed` hides vulnerabilities that have no fixed version yet (nothing you can upgrade to);
- `--exit-code 1` makes the run fail when findings remain after filtering (by default Trivy exits 0 whatever it finds);
- `--format sarif` writes a SARIF report; `--format cyclonedx` writes an SBOM;
- an ignore file (`.trivyignore`, or a YAML ignore file passed with `--ignorefile`) lists accepted findings, and entries can carry an expiry (in the YAML format a field named `expired_at`, in the plain format `exp:` followed by a date).

An **SBOM** (software bill of materials) is an inventory of the components in an artifact. **CycloneDX** (an OWASP and Ecma standard) is the format used here; SPDX is the other widely used one. Generating one per image at build time and storing it next to the image digest lets you answer "which of our images contain this library?" the day a new vulnerability is announced, without rebuilding anything. Signing the SBOM or attaching it to the image in a registry is C21-L15.

### 4.7 Gating policy

A policy is a written answer to "what blocks a release?". A workable starting policy for the Brewbase services:

1. **Secrets:** any finding blocks the pull request. No exceptions except a reviewed false-positive entry.
2. **Dependencies and images:** CRITICAL and HIGH findings **that have a fixed version** block. Findings without a fix are reported but do not block (there is nothing to upgrade to), and are tracked.
3. **SAST:** findings of the rules marked high-confidence and high-severity block; the rest are advisory comments.
4. **Exceptions:** any accepted finding needs an **owner**, a **reason** and an **expiry date** (30 days is a reasonable default), kept in a file under version control and reviewed like code. An expired exception stops applying, so the finding blocks again and someone must decide.
5. **Main stays green:** a new vulnerability published against unchanged code should open a ticket from the scheduled scan; it should not suddenly break every unrelated pull request.

The reasoning behind each rule: *fixed-only* means every blocking finding has an obvious next action; *expiry* means exceptions cannot silently become permanent; *separating new from old* (baselines, scheduled scans) keeps developers' trust in the gate. The lab's `policy_gate.py` implements points 2 and 4 over Trivy's JSON output so you can read the logic and change it.

### 4.8 SARIF, code scanning and noise management

**SARIF** (Static Analysis Results Interchange Format) is a JSON format for tool findings. GitHub **code scanning** accepts SARIF files (uploaded with the `github/codeql-action/upload-sarif` action; the job needs `security-events: write`) and shows findings as alerts on pull requests and in the Security tab, deduplicated across runs. Code scanning is free for public repositories. Give each tool a distinct `category` so that alerts from different scanners do not overwrite each other.

Noise is what kills these programmes. Ways to manage it: start with a baseline and fail only on **new** findings; tune or disable rules that are wrong for your code, in the open and with a comment; dismiss false positives in the alert UI with a reason; keep blocking rules few and trustworthy; review advisory findings on a schedule. Measure it: the percentage of alerts that lead to a change is a better health metric than the number of alerts.

## 5. Architecture and working principles

### 5.1 The security stage

```text
pull request
   |-- secrets      : gitleaks git (history) ---------> gitleaks.sarif --+
   |-- sast         : semgrep scan --sarif -----------> semgrep.sarif ---+--> upload-sarif --> code scanning alerts
   |-- dependencies : npm audit / dotnet / trivy fs                      |
   '-- image        : docker build -> trivy image ----> trivy.sarif -----+
                                      \-> CycloneDX SBOM --> stored with the build
                       gate: policy over the findings (block, waive, inform)
```

The jobs are independent, so they run in parallel (C11-L27 shows why that matters for duration). Each job writes its findings to a SARIF file, uploads it even when the job fails (`if: always()`), and then lets the gate decide. Uploading before failing matters: the developer needs the alert in the pull request, not just a red cross.

### 5.2 How the gate decides

For each finding the gate asks, in order: Is its severity one that blocks? If so, is there an unexpired exception for it? If not, does it have a fixed version (if the fixed-only rule is on)? The answers produce three groups: **block** (the run fails), **waived** (passes, listed with owner and expiry) and **informational** (passes, listed). The lab's `policy_gate.py` prints each group, so a pull request shows not just that it failed but exactly why and which exceptions it relied on.

```text
BLOCK  CRITICAL SYNTH-0001 example-lib 1.0.0 (fixed: 1.0.1) in package-lock.json
WAIVED MEDIUM   SYNTH-0004 example-http 4.1.0 (fixed: 4.2.0) in package-lock.json  [exception until 2026-12-17, owner team-orders]
INFO   HIGH     SYNTH-0002 example-parser 2.3.0 (fixed: none) in package-lock.json  [no fix available: not blocking]
summary: 1 blocking, 1 waived, 1 informational
```

(The IDs are synthetic; the lab's sample report is not a real scan.)

### 5.3 Least privilege and trust for the security stage

The scanners run on untrusted pull-request code, so everything from C11-L25 applies. Run them in `pull_request` (not `pull_request_target`), with `contents: read`, and give only the upload job `security-events: write`. SARIF upload from a fork pull request is limited by GitHub's permission model for forks, so alerts for fork PRs may need a separate trusted workflow or may be unavailable; check the current documentation when you design this for a public project. Tool versions are pinned like any dependency: an unpinned scanner is a supply-chain risk and a source of surprise failures when its rules change.

### 5.4 Keeping results with the artifact

For a release, three records belong together: the image **digest**, the **scan report** that cleared it (with the date, because the vulnerability database changes daily) and the **SBOM**. Store them as workflow artifacts or attach them to the registry entry. When something is found later, the SBOM answers "are we affected?" and the scan date answers "did we know?".

## 6. Real-world engineering examples

These are illustrative scenarios.

**The first scan.** A team enabled image scanning that blocked every HIGH finding. The first run reported more than 200, most in the operating-system layer of the base image and many with no fix. Developers added `|| true` to the step within the hour. The team replaced it with the fixed-only rule, moved to a smaller base image (C12-L17), and kept an expiring exceptions file; blocking findings dropped to a handful with clear upgrades.

**The secret in the third commit.** A developer committed a cloud key, noticed, and removed it in the next commit. Scanning the pull request diff found nothing; scanning full history did. The pipeline scans history on every pull request, and the team's runbook starts with rotating the key.

**A nightly surprise.** A dependency advisory was published overnight against a library that had not changed. The next morning every pull request failed the dependency gate. The team moved "new advisory against unchanged code" out of the pull-request gate into the scheduled scan, which opens a ticket with an owner and a due date, and kept the gate for findings introduced by the change.

**The exception that never expired.** A medium finding was waived "until the upgrade" with no date. Eight months later it was still there, and the library had a critical issue by then. The policy now requires an owner and an expiry on every exception, and the gate fails if an exception lacks either.

## 7. Technical demonstration

The policy gate runs anywhere with Python 3; the scanner commands are shown for Ubuntu 24.04 and were not run in the authoring environment (none of the scanners was installed), so treat their output as illustrative and check each tool's current documentation for options.

### 7.1 The policy gate, for real

```bash
python3 policy_gate.py --selftest
```

```text
PASS no exceptions, block CRITICAL and HIGH: three block, the MEDIUM is informational
PASS fixed-only: the HIGH with no fixed version stops blocking
PASS a live exception waives one finding
PASS an expired exception no longer waives, and the line says so
```

Run it on the lab's synthetic report with the policy "block CRITICAL, HIGH and MEDIUM, fixed-only":

```bash
python3 policy_gate.py sample/trivy-sample.json --exceptions exceptions.json --block CRITICAL,HIGH,MEDIUM --fixed-only; echo "exit $?"
```

```text
BLOCK  CRITICAL SYNTH-0001 example-lib 1.0.0 (fixed: 1.0.1) in package-lock.json
BLOCK  MEDIUM   SYNTH-0003 example-util 0.9.0 (fixed: 0.9.4) in package-lock.json
WAIVED MEDIUM   SYNTH-0004 example-http 4.1.0 (fixed: 4.2.0) in package-lock.json  [exception until <date 30 days after setup>, owner team-orders]
INFO   HIGH     SYNTH-0002 example-parser 2.3.0 (fixed: none) in package-lock.json  [no fix available: not blocking]
summary: 2 blocking, 1 waived, 1 informational
exit 1
```

Upgrade `example-lib` (remove SYNTH-0001) and add a second time-limited exception for SYNTH-0003, and the gate exits 0. Run the same command with `--today` set after the expiry date and it blocks again.

### 7.2 Secrets (Gitleaks)

```bash
gitleaks git --redact --report-format sarif --report-path gitleaks.sarif .
gitleaks dir --redact .            # a directory, no git history needed
```

A non-zero exit (1 by default) means leaks were found. Create a fake test token for the lab with a pattern the tool knows, for example `ghp_` followed by 36 random letters and digits, in a file on a branch; it is not a real credential and you should never use a real one.

### 7.3 Dependencies

```bash
npm audit --audit-level=high                      # exit non-zero at high or above
trivy fs --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 .
dotnet list package --vulnerable --include-transitive    # read the output: exit status is 0 even with findings
```

### 7.4 Static analysis (Semgrep Community Edition)

```bash
semgrep scan --config p/default --sarif --output semgrep.sarif --error .
```

On the lab's `planted/server.js`, which concatenates a query parameter into `exec("ls " + dir)`, the default rules are expected to report a command-injection finding and exit non-zero because of `--error`.

### 7.5 Image scan, gate and SBOM (Trivy)

```bash
docker build -t orders-api:ci .
trivy image --format sarif --output trivy.sarif --severity HIGH,CRITICAL --ignore-unfixed orders-api:ci
trivy image --exit-code 1 --severity HIGH,CRITICAL --ignore-unfixed --ignorefile .trivyignore.yaml orders-api:ci
trivy image --format cyclonedx --output sbom.cdx.json orders-api:ci
```

```yaml
# .trivyignore.yaml (YAML ignore file; experimental format, passed with --ignorefile)
vulnerabilities:
  - id: CVE-XXXX-NNNNN          # a real identifier goes here
    statement: "Not reachable; upgrade scheduled; owner team-orders"
    expired_at: 2026-12-17      # after this date the entry stops applying
```

The SBOM is a JSON file listing every component with name, version and package URL; keep it with the build artifacts.

### 7.6 Uploading SARIF

```yaml
- uses: github/codeql-action/upload-sarif@<full commit SHA>   # pinned, per C11-L25
  if: always()
  with:
    sarif_file: trivy.sarif
    category: trivy-image
```

The job needs `permissions: security-events: write`. The alerts appear under the repository's Security tab and as annotations on the pull request.

## 8. Hands-on lab

**C11-LAB26: Security gates for orders-api and inventory-api** ([lab folder](../labs/LAB26_Security_Gates_For_Orders_API_And_Inventory_API/README.md)). Automation: partial (the gating policy runs locally and is checked unattended; wiring the security stage into both service pipelines, planting issues on a branch and seeing SARIF alerts need a public GitHub repository and are manual). About 180 minutes.

You add a security stage to both service pipelines (Gitleaks, Semgrep Community Edition, dependency and image scanning with Trivy, and a CycloneDX SBOM attached to the build). On a branch you plant a fake secret, a vulnerable dependency and an injection flaw; each must fail the pull request at the right stage with a SARIF alert. An approved, time-limited exception lets one medium finding pass, and `main` stays green.

Check your work with `bash check.sh` in the lab folder (it covers the policy and the workflow's structure; the GitHub steps are checked by looking at your pull requests).

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| The scan step never fails | Scanner's default exit code is 0 (Trivy), or `\|\| true` | Use `--exit-code 1` (and severity filters); never swallow the exit status |
| Hundreds of findings on day one | No severity filter, no fixed-only, base image large | Filter, use fixed-only, smaller base image, baseline for old findings |
| Gate breaks unrelated pull requests overnight | New advisory against unchanged code in the PR gate | Scheduled scan for new advisories; gate on what the change introduced |
| Secret found only in history | Scanned the working tree or diff only | Scan history (`gitleaks git`) with full checkout (`fetch-depth: 0`) |
| `dotnet list package --vulnerable` never fails | Exit status is 0 | Parse output, or use NuGet audit warnings as errors |
| SARIF upload fails | Missing `security-events: write`, wrong file path, fork PR limits | Grant it to that job only; check the path; consult the fork rules |
| Alerts from two tools overwrite each other | Same category | Distinct `category` per tool |
| Exceptions pile up | No owner or expiry | Gate rejects exceptions without owner, reason and expiry |
| Scanner behaviour changes between runs | Unpinned scanner and a daily-changing database | Pin versions; record the scan date; cache the database sensibly |
| False positive blocks the team | Rule is wrong for this code | Suppress with a comment and review, or tune the rule; do not disable the stage |

**Debugging approach:** run the failing scanner locally with the same arguments and read its raw report, then check the gate's input (is the finding real, is it fixed, is an exception expired).

## 10. Best practices

- Put cheap checks first (pre-commit and pull request) and keep slow ones where they matter (release); rescan on a schedule.
- Write the gating policy down; start with secrets, then fixed CRITICAL and HIGH.
- Make every exception carry an owner, a reason and an expiry, and let expired exceptions block.
- Rotate any exposed secret before cleaning history.
- Pin scanner versions and record the scan date with the result.
- Upload SARIF before failing, one category per tool.
- Produce an SBOM per image and keep it with the digest.
- Gate on what a change introduces; handle new advisories through a scheduled scan and tickets.
- Run the security stage with least privilege on untrusted code (C11-L25).
- Measure usefulness: alerts that led to changes, not alert counts.

## 11. Knowledge check

1. **(Multiple choice)** Which Trivy option makes the process exit non-zero when findings remain? (a) `--severity`, (b) `--ignore-unfixed`, (c) `--exit-code 1`, (d) `--format sarif`.
2. **(Multiple choice)** Which check can find a vulnerable operating-system package from the base image? (a) Gitleaks, (b) `npm audit`, (c) Semgrep, (d) Image scanning.
3. **(Conceptual)** Explain why scanning only the latest commit with a secret scanner is not enough, and what to do when a secret is found.
4. **(Conceptual)** Why does the policy in section 4.7 not block findings that have no fixed version, and what keeps those findings from being forgotten?
5. **(Conceptual)** What does a CycloneDX SBOM let you answer, and when?
6. **(Scenario)** A new CVE is published on Monday against a dependency of `orders-api`. Every pull request now fails the dependency gate. What is wrong with the design and how do you fix it?
7. **(Scenario)** A developer asks to waive a finding "for now". What must the exception contain, and what happens on the expiry date?
8. **(Scenario)** `dotnet list package --vulnerable` shows two vulnerable packages and the pipeline step is green. Why, and what are two ways to make it fail?
9. **(Practical)** Write the Trivy command that scans an image, ignores unfixed findings, considers only HIGH and CRITICAL, uses an ignore file and exits 1 on remaining findings.
10. **(Conceptual)** Why upload SARIF with `if: always()` and give each tool its own `category`?

Answers are in `exercises/L26_answers.md`.

## 12. Practical assignment

**A security stage with a written policy.** For `orders-api` (Node.js) and `inventory-api` (.NET):

1. Write `SECURITY_POLICY.md` (one page): what blocks, what does not, the exception rules and the scan schedule.
2. Implement the security stage as a workflow (secrets, SAST, dependencies, image, SBOM, SARIF upload) with pinned actions and least privilege.
3. Extend `policy_gate.py` so that it also **fails an exception file whose entry has an expiry more than 90 days away**, with a self-test case, and use it in the workflow for the Trivy JSON report.
4. Plant a fake secret, a vulnerable dependency and an injection flaw on a branch and show each failing at the right stage; then add one approved, time-limited exception for a medium finding and show the pull request passing.
5. Show `main` green and the SBOM stored as a build artifact.

Acceptance criteria: (1) each planted problem fails the correct stage with a SARIF alert; (2) the exception has owner, reason and an expiry within 90 days, and the gate fails an over-long one; (3) the SBOM exists for each image; (4) the policy document matches what the workflow enforces; (5) `bash check.sh` passes. Hints in `exercises/L26_hints.md`; reference solution in `exercises/L26_solution.md`.

## 13. Lesson summary

- Four checks answer four questions: secrets (Gitleaks), dependencies (`npm audit`, Trivy, OSV-Scanner), code (Semgrep Community Edition or Opengrep) and images (Trivy); they overlap deliberately.
- Place them by cost: pre-commit and pull request for fast checks, release for the exact digest, nightly rescans for new advisories.
- Scanners often exit 0 by default; gating needs explicit exit codes, severity filters and fixed-only rules.
- A written policy with expiring, owned exceptions keeps the gate trusted.
- An SBOM per image answers "are we affected?" later; SARIF and code scanning put findings where developers work.
- Next, C11-L27 makes the pipeline fast, including the security stage.

## 14. Further learning

Optional:

- **Trivy documentation**, Aqua Security: severity filters, ignore files, SARIF and CycloneDX output.
- **Gitleaks**, project repository: scan modes, reports, baselines.
- **Semgrep documentation**, Semgrep: scanning, rules and SARIF output (and the Opengrep project for the fork).
- **CycloneDX SBOM standard**, OWASP Foundation and Ecma International: the format and tooling.
