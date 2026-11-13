# C10-L03 CALMS assessment of a case organisation: reference solution and marking notes

`labs/LAB03_CALMS_Assessment_Of_A_Case_Organisation/solution.sh` writes this assessment into the working folder. It is one defensible answer; other well-evidenced scores are acceptable.

## Scores and evidence

| Dimension | Score | Evidence (exact quotation from the case file) | Reasoning |
|---|---|---|---|
| Culture | 1 | "Developers throw code over the wall and expect us to make it work." | Two departments with separate goals, a wall between them, and a leadership instruction that engineers should not talk across it. |
| Automation | 2 | "Builds are made on a developer's laptop and copied to the servers by that engineer." | Manual builds and a 31-page release document; one shared test environment rebuilt by hand. There is a defect tool and a regular release rhythm, so not 1. |
| Lean | 2 | "We finish a feature in about three weeks and then it sits." | Large monthly batches (38 to 60 changes), a cut-off date, a feature waiting weeks; no sign of flow measurement. Some regularity in the calendar keeps it above 1. |
| Measurement | 1 | "Nobody tracks the time from a commit to production, the share of releases that cause an incident, or the time to restore service." | Only departmental measures (story points, availability, open defects). The measures that link development and operations are missing. |
| Sharing | 2 | "The channel was closed after three weeks." | A shared channel was closed, the architecture document is lost, retrospectives are cancelled. Some documents and a defect tool exist, so not 1. |

## Westrum classification: bureaucratic

- Failure leads to **justice**: "The developer did not follow the change procedure and did not update the release document." The review asks who broke the rule and prescribes retraining and a signature line.
- Responsibilities are **compartmented**: "Operations owns the servers, and I have never seen the production configuration." and "Not my department."
- Messengers are **neglected, not shot**: the tester was told to log the problem and it joined 212 open defects; nobody was punished, but nothing happened. That is why this is bureaucratic rather than pathological.
- A case can be made for pathological tendencies in one moment (the instruction not to tell the board about failing tests suggests fear of the approval process), so mention the nuance. A pathological classification is not supported by the overall pattern: nobody is punished for speaking, rules and process dominate.

## Improvements (each doable within a quarter)

| Dimension | Action | Owner | Days | Measure |
|---|---|---|---|---|
| Measurement | Start recording the date of every commit and production deploy and report median lead time and change failure rate each month | Head of Development with the operations lead | 30 | Both figures appear on the monthly report and are discussed in a retrospective |
| Automation | Build every release on a CI server from the repository and deploy with a script instead of the 31-page document and laptop build | Operations lead with two developers | 60 | Zero manual build steps in the next release; release duration under 4 hours |
| Culture | Replace the review-board wording with a blameless review that asks what made the missing database setting possible; publish it to both departments | Head of Operations | 45 | The next incident report lists contributing system factors and no individual blame |
| Sharing | Reopen the shared developer and operations chat channel with the director's approval and add a fortnightly joint release review | Product owner | 14 | Channel is active and the review has been held at least twice |

## Note for the head of engineering (model, about 190 words)

See the end of `westrum.md` in `solution.sh`. Key points: start with measurement and the incident review because they are cheap and visible; cite the release calendar (five of six releases needed two or more hot-fixes within a week); say what to look for after a quarter.

## Rubric (16 points)

| Criterion | Points |
|---|---|
| Five scores, each backed by an exact quotation that supports it (check.sh) | 5 |
| Scores are plausible and consistent with the case (a reviewer may accept other values with good reasoning) | 2 |
| Westrum classification matches behaviours and cites at least two behaviours correctly | 3 |
| At least three improvements that are concrete, owned, dated within 90 days and measurable | 3 |
| Improvements are prioritised and cover at least two dimensions | 1 |
| The note is clear, uses a number from the case, says what to look for after a quarter and avoids jargon | 2 |

12 or more passes. Common weaknesses: paraphrasing instead of quoting; scoring from the interviewer's tone instead of facts; improvements without owners or measures; classifying as generative because people were polite in interviews.
