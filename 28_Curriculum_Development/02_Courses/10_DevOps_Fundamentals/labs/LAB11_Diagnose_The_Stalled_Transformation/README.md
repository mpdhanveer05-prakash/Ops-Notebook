# C10-LAB11 Diagnose the stalled transformation

> Lesson: [C10-L11 Anti-patterns and how organisations improve](../../lessons/L11_Anti_Patterns_And_How_Organisations_Improve.md) · Tier: `local` · Cost: free · About 100 minutes · Status: draft · Starts from a broken environment

## Objective

Start from the symptom: two years after buying new CI/CD tools, Northgate Mutual's releases are no faster and outages have increased. From the dossier identify at least four anti-patterns with evidence and write a 90-day plan. Separately, analyse one public engineering case study with the course template.

## Environment and cost

A text editor and Bash (only for the optional structural check). Free, offline for the dossier part; the case study needs one web page from the course reading list. The dossier is fictional.

## Prerequisites

C10-L11 sections 4.1 to 4.5; C10-L02 (value streams, flow efficiency) and C10-L09/L10 (metrics) for the evidence.

## What you will build (sketch)

```text
~/c10-lab11/
  dossier/    survey.csv  pipeline_stats.csv  org_chart.md  change_policy.md  incidents.csv  README.md  practice_blog_post.md
  templates/  case_study_template.md
  work/       anti_patterns.md  plan_90_days.md  case_study.md          (you write these)
```

## Steps

### Step 1: set up

```bash
cd LAB11_Diagnose_The_Stalled_Transformation
bash setup.sh
bash check.sh; echo "exit $?"      # fails on purpose: the work files do not exist yet
```

### Step 2: read the dossier

Read the six files. Evidence IDs: S1-S9 survey statements; `P-YYYY-MM` rows of pipeline_stats.csv; O1-O8 org chart items; C1-C8 change policy clauses; I01-I16 incidents. Compute a few numbers yourself: change in median commit-to-production days between the first and last month, the share of the 61 applications on the new pipeline, the share of incidents caused by a change, and who resolved the incidents.

```bash
column -s, -t ~/c10-lab11/dossier/pipeline_stats.csv | head -3
cut -d, -f5 ~/c10-lab11/dossier/incidents.csv | sort | uniq -c
cut -d, -f6 ~/c10-lab11/dossier/incidents.csv | sort | uniq -c
```

### Step 3: write anti_patterns.md

At least four anti-patterns from the lesson's catalogue. Use this format for each, because `check.sh` looks for it:

```text
### AP-1: Name of the anti-pattern
Evidence: O1 (what it says), P-2026-11 (what the numbers show) ...
Reading: one or two sentences on why this explains the symptom, in system language, not blaming people.
```

### Step 4: find the constraint and write plan_90_days.md

Use the dossier numbers to name the constraint (where does the time go?). Then write a plan with three phases, headed exactly `Days 1-30`, `Days 31-60` and `Days 61-90`. Each action has a line beginning `Target:` with a number and a baseline. Include a review cadence line.

### Step 5: the case study

Pick one source from the reading list for this course (for example an engineering blog post from the GitHub engineering blog, or a write-up indexed by How They SRE, as listed in `Further_Reading.md`). Practise first on `dossier/practice_blog_post.md`, a fictional post with deliberate gaps. Then fill `templates/case_study_template.md` for your chosen source into `work/case_study.md`: a `Source:` line (title, publisher, date, URL) and the five sections Context, Problem, Practice, Evidence, Transferability, each at least a few sentences.

### Step 6: check structure, then self-review with the rubric

```bash
bash check.sh
```

`check.sh` only checks structure: four or more anti-pattern entries each with an `Evidence:` line citing dossier IDs, the three phase headings, at least three numeric `Target:` lines, a review line, a source line and all five case-study sections. Then review your own work against this rubric:

| Criterion | Good looks like |
|---|---|
| Anti-patterns | At least four, each matching its definition, each with at least two pieces of cited evidence |
| Root cause | The constraint is named and supported by numbers, not by opinion |
| Plan | Small experiments on two or three applications, no new tool purchase, targets with baselines, review cadence |
| Language | Blameless: systems and decisions, not people |
| Case study | Facts separated from claims; missing evidence called out; transferability conditions stated |

## Validation

Partial automation: the scripts check structure only. A person (or the learner against the rubric) judges the quality. After `setup.sh`, `check.sh` fails; after `solution.sh`, it passes.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `anti-pattern(s) lack an Evidence line` | The line does not start with `Evidence:`, or cites no ID | Start the line with `Evidence:` and cite IDs such as S5, O5, C7, I03, P-2026-11 |
| `plan lacks phase` | Different heading text | Use `Days 1-30`, `Days 31-60`, `Days 61-90` |
| `needs at least 3 Target lines` | `Target:` line without a digit | Put baseline and goal numbers in the line |
| `case study section ... under 15 words` | Section left as a prompt | Replace the prompt with your analysis |

## Cleanup

```bash
bash cleanup.sh
```

## Stretch goals

- Map the value stream for claims-portal from the dossier numbers and compute its flow efficiency.
- Add a "what we will not do" section to the plan, naming two tempting actions and why they wait.
- Analyse a second case study and compare the transferability sections.
