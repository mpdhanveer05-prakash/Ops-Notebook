# C10-LAB03 CALMS assessment of a case organisation

> Lesson: [C10-L03 CALMS and the culture that makes DevOps work](../../lessons/L03_CALMS_And_The_Culture_That_Makes_DevOps_Work.md) · Tier: `local` · Cost: free · About 90 minutes · Status: draft

## Objective

Read a case file for a fictional retail company, score it on CALMS and classify its Westrum culture with evidence for every judgement, and propose improvements that can be done within one quarter.

## Environment and cost

Any machine with Bash (Linux, macOS, WSL2, or Git Bash on Windows), Python 3 and a text editor. No account, no network, no cost. Northgate Home & Garden and its people are invented.

## Prerequisites

C10-L03 read, especially sections 4.1, 4.2 and 5.2.

## Tools and versions

Bash 4 or newer; Python 3.12 or newer (standard library only). The scripts were run on Git Bash (Windows) during authoring; they have not been run on Ubuntu 24.04 or in CI.

## What you will build

```text
~/c10-lab03/
  case_file.md        interviews, release calendar, incident report, chat excerpts (given)
  scores.csv          dimension,score,evidence   (five rows)
  westrum.md          classification, supporting quotations and a short note
  improvements.csv    dimension,action,owner,days,measure   (three or more rows)
```

## Steps

1. **Create the working folder.**

   ```bash
   bash setup.sh
   ```

   ```text
   Lab folder ready: /home/you/c10-lab03
   Read /home/you/c10-lab03/case_file.md, fill in scores.csv, westrum.md and improvements.csv, then run check.sh
   ```

2. **Read `case_file.md` twice.** First for the story, then with the five CALMS headings next to you, copying candidate quotations under each.

3. **Fill in `scores.csv`.** One row per dimension (`culture`, `automation`, `lean`, `measurement`, `sharing`): a whole-number score from 1 (the opposite of the practice is normal) to 5 (the practice is normal and visible) and one exact quotation from the case file (25 characters or more). If the quotation contains a comma, wrap the cell in double quotes. Use a different quotation for each dimension.

4. **Fill in `westrum.md`.** Write `classification: pathological`, `bureaucratic` or `generative`, then at least two exact quotations in double quotes, each with a sentence saying which Westrum behaviour it shows. Add a note of 120 to 200 words for the new head of engineering: which single improvement first, why, and what to look for after a quarter.

5. **Fill in `improvements.csv`.** At least three rows covering at least two dimensions. `action` needs at least 8 words, `owner` a role, `days` a number from 1 to 90, `measure` at least 4 words.

6. **Check your work.**

   ```bash
   bash check.sh
   ```

   Expected when finished: PASS lines for the five dimensions, the Westrum quotations and the improvements, then `All checks passed`.

## Validation

`check.sh` runs `files/validate.py`. It checks structure and evidence: five CALMS rows with scores 1 to 5; each evidence cell is a quotation of 25 or more characters that really appears in the case file; no repeated quotations; scores not all equal; a Westrum classification that matches the behaviours in the case (the case was written so that one answer fits best: justify yours from the behaviours); at least two exact quotations in `westrum.md`; and complete, time-boxed improvements. It cannot judge your reasoning. A reviewer scores the lab with this rubric:

| Criterion | Points |
|---|---|
| Quotations support the scores they are attached to | 5 |
| Scores are plausible and consistent with each other | 2 |
| Westrum classification is justified from behaviours (messengers, responsibility, failure) | 3 |
| Improvements are concrete, owned, dated and measurable | 3 |
| Improvements are prioritised, and the note names one first with reasons and a way to tell it worked | 3 |

16 points; 12 or more passes.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `evidence must be a quotation of at least 25 characters copied exactly` | Paraphrased, curly quotes, or a line break in the middle | Copy and paste one sentence from `case_file.md` |
| `scores.csv needs exactly the rows [...]` | A dimension name misspelt or a row missing | Use the five lower-case words as given in the template |
| `classification does not match the case behaviours` | Classified from tone or from the interviewer's impression | Re-read the incident report: who is blamed, and what is asked after the failure? |
| `improvement N: days must be 1 to 90` | A year or a quarter written as text | Use a number of days |
| CSV cells shift columns | A comma inside an unquoted cell | Wrap the cell in double quotes |

## Cleanup

```bash
bash cleanup.sh
```

It refuses to delete a folder whose name does not end in `c10-lab03`.

## Stretch goals

- Add a one-line prediction for each improvement: which of lead time, failure rate and recovery time would it move, and by roughly how much?
- Re-read the case and find one thing the organisation does well. Add it to `westrum.md` as a strength to protect.
- Write a short blameless version of the incident report in section C of the case file.
