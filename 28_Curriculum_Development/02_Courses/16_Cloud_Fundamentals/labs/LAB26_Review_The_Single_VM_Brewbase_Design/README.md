# C16-LAB26 Review the single-VM Brewbase design

> Lesson: [C16-L26 Well-architected reviews and architecture decisions](../../lessons/L26_Well_Architected_Reviews_And_Architecture_Decisions.md) · Tier: `local` · Cost: free · About 90 minutes · Automation: full · Status: draft

## Objective

Review the single-VM Brewbase design against all six pillars, record at least twelve risks with severity and owner, write three architecture decision records that state their rejected alternatives, and order an improvement backlog. Success: the review covers every pillar and the ADRs state rejected alternatives (`check.sh` verifies the structure).

## Environment and cost

Any machine with Bash and Python 3.9 or newer (Ubuntu 24.04 is the reference; macOS and Windows with Git Bash also work). A text editor. Free. Nothing is created in any cloud account.

## Prerequisites

Lesson C16-L26 read. A feeling for the single-VM design from C16-LAB12 and the cost comparison from C16-L24. The design is included so the lab runs standalone.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Python | 3.9+ | standard library only; recorded with 3.13.17 |
| Text editor | any | CSV and Markdown files |

## What you will build

```text
~/c16-lab26/
  design_single_vm.md      the system under review (read only)
  review/
    risks.csv              id,pillar,risk,impact,likelihood,severity,owner,mitigation
    adr/ADR-001-....md     three or more ADRs
    backlog.csv            rank,risk_id,action,effort
```

## Steps

### Step 1: set up

```bash
cd labs/LAB26_Review_The_Single_VM_Brewbase_Design
bash setup.sh
bash check.sh        # FAIL lines: the review is empty
```

Use `export PYTHON=python` first if `python3` is not found. Use `C16_LAB26_DIR` to pick another folder.

### Step 2: describe the workload

Read `design_single_vm.md`. Before looking for risks, write three lines at the top of your own notes: what Brewbase production is for, the traffic, and the recovery targets (propose an RTO and an RPO from the owner's statements).

### Step 3: ask the questions, pillar by pillar

Walk the six pillars in order (operational-excellence, security, reliability, performance-efficiency, cost-optimization, sustainability), using the Brewbase questions in lesson section 4.2. For each, find the fact in the design that answers it.

### Step 4: record the risks

Add one row per risk to `review/risks.csv`. Use the pillar names exactly as listed above (the British spelling "cost-optimisation" is also accepted). Severity is `High`, `Medium` or `Low`. Quote fields that contain commas:

```text
R01,security,"SSH open to the internet with a shared key","Account takeover",High,High,platform-engineer,"Restrict SSH; per-person keys; MFA"
```

You need at least twelve risks, at least two rated High, every pillar present, and an owner and a mitigation on every row.

### Step 5: write three ADRs

Copy `review/adr/ADR-TEMPLATE.txt` to `review/adr/ADR-001-<title>.md` and so on. Each ADR needs the headings Status, Context, Decision, Consequences and Rejected alternatives (at least two list items), must name at least two pillars in tension, and must refer to a risk id (for example `R05`). Pick decisions that are hard to reverse and that trade one pillar against another.

### Step 6: order the backlog

In `review/backlog.csv` write `rank,risk_id,action,effort` rows: ranks 1..N without gaps, every High risk present, all High before Medium before Low, each with a short action and an effort.

## Validation

```bash
bash check.sh
```

Expected when complete (25 lines for a review like the reference; more ADRs add lines):

```text
PASS risks.csv has the required columns
PASS 15 risks recorded (need at least 12)
PASS every pillar has at least one risk
...
PASS backlog is ordered by severity (High, then Medium, then Low)
```

The check proves structure only. Ask a colleague or mentor to challenge your severities and your rejected alternatives, and compare with the reference (`bash solution.sh` installs it into the workspace, overwriting your files, so copy yours first).

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `lacks columns [...]` | Header row changed | Restore the header exactly |
| `unknown pillar names` | Spelling | Use the six names exactly |
| `pillars with no risk` | A pillar skipped | Re-read its question in the lesson |
| `lists 0 rejected alternatives` | Not a bullet list | Start each alternative with `-` or `1.` under the heading |
| `refers to a risk id` fails | ADR does not mention an id | Write the id, for example `R05`, in Status or Context |
| `python3: command not found` | Interpreter is `python` | `export PYTHON=python` |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned     # PASS ... is gone
```

Nothing was created in any cloud account.

## Stretch goals

- Re-rate the risks after the first three backlog items are done and see what the review would look like next quarter.
- Add an operational readiness section: which of the readiness questions in lesson 4.8 can you not yet answer with evidence?
- Review the two-zone design from C16-L24 and list the new risks it introduces (for example cross-zone cost, more moving parts).
