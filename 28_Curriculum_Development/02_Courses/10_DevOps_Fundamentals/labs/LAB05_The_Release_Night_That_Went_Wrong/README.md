# C10-LAB05 The release night that went wrong

> Lesson: [C10-L05 Team structures and collaboration](../../lessons/L05_Team_Structures_And_Collaboration.md) · Tier: `local` · Cost: free · About 90 minutes · Status: draft · Broken start: yes (the incident has already happened; you write the missing summary)

## Objective

Brewbase's Friday release caused a 3-hour checkout outage and every team says someone else caused it. From the timeline, chat log, ticket history and org chart, find the collaboration and structural causes (hand-offs, unclear ownership, missing feedback) and write a **blameless incident summary** with three structural recommendations.

## Environment and cost

Any machine with Python 3.8 or newer and Bash (Ubuntu 24.04, macOS, WSL2 or Git Bash on Windows). No network, no account, no installation. Free.

## Prerequisites

C10-L05 read (Conway's law, team types, hand-offs); a text editor.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Python | 3.8+ | recorded with 3.13.17; standard library only |
| Bash | 4+ | `setup.sh`, `check.sh`, `cleanup.sh` |

## What you will build (sketch)

```text
~/c10-lab05/
  timeline.csv  tickets.csv  chat.txt  org.yaml     the evidence (do not edit)
  analyse.py                                        measures waits and hand-offs
  check_summary.py                                  used by check.sh
  incident_summary.md                               YOUR deliverable
```

## Steps

### Step 1: set up and read the evidence

```bash
cd labs/LAB05_The_Release_Night_That_Went_Wrong     # the lab folder
bash setup.sh
python3 ~/c10-lab05/analyse.py ~/c10-lab05          # use python on Windows
```

```text
outage: 2026-10-30T20:36 to 2026-10-30T23:41 = 185 minutes (3 h 5 min)
first alert: T09 after 16 min, seen by nobody (routed to an Ops mailbox)
first Ordering engagement: T12 after 54 min
first DBA action: T15 after 114 min
teams involved during the outage: 5 (Ops, Support, Ordering, DBA, CAB)
hand-offs during the outage: 3 (T13, T14, T16)
ticket waits (opened to accepted):
  CHG-4411  Ordering -> CAB  waited 390 min
  INC-9021  Ordering -> DBA  waited 45 min
  INC-9022       DBA -> CAB  waited 15 min
waiting in incident tickets: 60 min of 185 min (32%)
```

Open `timeline.csv`, `chat.txt`, `tickets.csv` and `org.yaml`. The IDs T01 to T21 are the timeline rows you will cite.

### Step 2: find who knew what, and when

Make a table with one row per team (Ordering, QA, Ops, DBA, CAB, Support). For each, write: what it owned, what it could see, what it was told, and which timeline rows prove it. Look for the places where the person who knew was not the person who could act.

### Step 3: separate causes from reactions

List what made the failure likely (before T08) and what made it last 185 minutes (after T08). Each cause must be a property of the system, not a person: an approval that applies to a ticket instead of the artifact, a production no developer can see, an alert nobody receives. Rewrite any sentence that says "X should have".

### Step 4: write `~/c10-lab05/incident_summary.md`

Use these headings exactly: `Summary`, `Impact`, `Timeline`, `Contributing causes`, `What went well`, `Recommendations`, `Target structure` (80 to 150 words: the teams you propose, each with its type, what it owns and the interaction mode between teams that must work together; the lesson assignment, Part B). Rules:

- Cite timeline rows by ID (T03, T07 ...) for every claim; state the outage length as 185 minutes (3 hours 5 minutes).
- Name roles and teams only, never people.
- Write at least three recommendations as `R1.`, `R2.`, `R3.` lines. Each states a **structural** change (ownership, interfaces, feedback or team shape, not "be more careful"), ends with `Owner: <role>.` and cites at least one timeline row as `Evidence: T..`.

### Step 5: check your work

```bash
bash check.sh
```

```text
PASS section 'Summary' present
...
PASS uses no blaming language
```

Before you write the summary, `check.sh` fails (that is the broken start): `FAIL incident_summary.md not found`.

## Validation

`check.sh` checks mechanically: the seven sections exist; at least six real event IDs are cited and none invented; the outage length is stated; at least three recommendations each have an owner and cite evidence; hand-offs, ownership and feedback are discussed; no individual is named; no blaming phrase (for example "fault of", "careless") appears. It cannot judge whether your causes are right, so also review your own summary with this rubric (each 0 to 2): causes supported by the timeline; both the likely-to-fail and slow-to-recover causes found; recommendations structural and testable; no individual blamed; what went well recorded.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `python3: command not found` or the Microsoft Store opens | Only `python` exists (Windows) | `export PYTHON=python` before `bash check.sh`, and call `python` instead of `python3` |
| `FAIL ... at least 3 numbered recommendations` | Recommendations are not written as `R1.`, `R2.` ... at the start of a line | Start each line with `R1.` (a leading `- ` is fine) |
| `FAIL names no individual` | A first name from the chat log appears | Replace with the role: developer, team lead, release engineer, DBA |
| `FAIL uses no blaming language` | Words such as "fault of", "careless" or "blamed" appear | Describe the condition instead: "the approval did not cover v2" |

## Cleanup

```bash
bash cleanup.sh
```

Removes `~/c10-lab05`. Copy your summary elsewhere first if you want to keep it.

## Stretch goals

- Draw the current org chart and the same chart after your recommendations; mark where each hand-off in T13, T14 and T16 disappears.
- Estimate how much of the 185 minutes each recommendation would have removed, and say which numbers are guesses.
- Add a fifth recommendation about the runbook and say which of the four you would do first and why.
