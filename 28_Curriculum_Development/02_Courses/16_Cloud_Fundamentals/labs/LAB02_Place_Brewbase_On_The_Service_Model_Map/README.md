# C16-LAB02 Place Brewbase on the service-model map

> Lesson: [C16-L02 Service models and the shared-responsibility line](../../lessons/L02_Service_Models_And_The_Shared_Responsibility_Line.md) · Tier: `local` · Cost: free · About 60 to 90 minutes · Status: draft

## Objective

Build a responsibility matrix for the seven Brewbase components under three migration options and write a one-page recommendation that a reviewer can check against a rubric.

## Environment and cost

Any machine with Bash (Linux, macOS, WSL2, or Git Bash on Windows) and a text editor. No cloud account, no network, no cost.

## Prerequisites

C16-L01 and C16-L02 read. You need the table in section 4.4 of the lesson.

## Tools and versions

Bash 4 or newer, `awk`, `cut`, `tr`, `wc` (standard). The scripts were run on Git Bash (Windows) during authoring; they have not been run on Ubuntu 24.04.

## What you will build

```text
~/c16-lab02/
  components.csv       the seven Brewbase components (given)
  rubric.md            how the recommendation is scored (given)
  matrix.csv           21 rows: you fill model, patches, backs_up, scales, secures_access
  recommendation.md    your one-page recommendation
```

The three options:

| Option | Meaning |
|---|---|
| A | Everything on virtual machines (lift and shift of the old server into several VMs) |
| B | Managed PostgreSQL, the rest on virtual machines |
| C | Application components as containers on a managed container service; managed PostgreSQL, managed cache and managed queue |

## Steps

1. **Create the working folder.**

   ```bash
   bash setup.sh
   ```

   Expected output:

   ```text
   Lab folder ready: /home/you/c16-lab02
   Edit /home/you/c16-lab02/matrix.csv and /home/you/c16-lab02/recommendation.md, then run check.sh
   ```

   Set `LAB_DIR=/some/path/c16-lab02` first if you want a different folder.

2. **Fill in `matrix.csv`.** Each row has `component,option,model,patches,backs_up,scales,secures_access`. `model` is one of IaaS, PaaS, CaaS, FaaS, SaaS. The four responsibility columns take `provider`, `customer` or `shared`. Rules: access is never `provider`; IaaS means the customer patches the OS; PaaS and SaaS mean the provider (or shared) patches; a managed database is PaaS in options B and C.

   Why: "shared" is the interesting value. For backups it means the provider runs the mechanism and you configure, protect and test it.

3. **Write `recommendation.md`.** 200 to 500 words. Name one option, give three reasons citing matrix rows (for example "postgres/C"), name the main risk and its mitigation, say who tests the shared items and when, and write the section "What does not change whichever option we pick". Use the owner's goals from C16-L01: peak load, loss of the building, tested backup, not one person.

4. **Check your work.**

   ```bash
   bash check.sh
   ```

   Expected when finished:

   ```text
   PASS header is correct
   PASS 21 data rows
   PASS all rows present with valid values and consistent with their service model
   PASS recommendation has 344 words
   ...
   ALL CHECKS PASSED
   ```

5. **Self-score** the recommendation with `rubric.md` (pass: 12 of 16).

## Validation

`check.sh` verifies: header, 21 rows, each component/option exactly once, values valid, access never provider-only, patching consistent with model, the managed-database rule, the recommendation word count, and keywords (option, "what does not change", peak, backup, identity, building/region/zone). It does not judge quality; the rubric does.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL header must be ...` | A spreadsheet changed the header or used `;` | Re-save as comma-separated CSV with the original header |
| `FAIL ... found 0` for many rows | File saved with different line endings or an empty row | Check with `cat -A matrix.csv`; remove blank lines |
| `FAIL postgres/A: ... must be IaaS` | Option A has no managed database | Use IaaS for postgres in option A |
| Word count FAIL | The check counts all words including headings | Aim for 250 to 450 words |

## Cleanup

```bash
bash cleanup.sh
```

Removes only the `c16-lab02` folder.

## Stretch goals

- Add a fourth option D that runs `orders-api` and `worker` as functions. What happens to the matrix for components that keep state?
- Add a column `portability` (low, medium, high) and justify it for the queue under option C.
- Replace "provider/customer/shared" with RACI letters and add a named person for each task.
