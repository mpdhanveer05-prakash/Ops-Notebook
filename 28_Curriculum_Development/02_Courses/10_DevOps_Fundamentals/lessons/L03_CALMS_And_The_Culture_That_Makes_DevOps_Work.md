---
id: C10-L03
course: C10
module: C10-M2
title: CALMS and the culture that makes DevOps work
level: beginner
type: mixed
estimated_minutes: 120
prerequisites: [C10-L02]
environment: local
cost: "Free. No accounts and no paid services."
tools: ["Bash (Linux, macOS, WSL2 or Git Bash on Windows)", "Python 3.12 or newer", "A text editor"]
diagrams: [C10-D03]
labs: [C10-LAB03]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# CALMS and the culture that makes DevOps work

## 1. Lesson introduction

Two companies adopt the same pipeline tool in the same month. In the first, a developer who notices that a deployment script is unsafe says so in the team chat, an operations engineer replies within the hour, and by the end of the week the script is fixed and the fix is shared. In the second, the same developer says nothing, because the last person who raised a problem was told it was "not their department", and the unsafe script is finally noticed during an outage. Same tool, same month, very different results. The difference is **culture**: the habits of behaviour that decide what happens to information, to mistakes and to responsibility.

Culture sounds vague, and it is often treated as vague: a poster, a values workshop, a slogan about "breaking down silos". This lesson makes it concrete. You will learn **CALMS**, a five-part checklist (Culture, Automation, Lean, Measurement, Sharing) for looking at a DevOps practice as a whole, and the **Westrum typology**, a simple model of how organisations handle information that classifies them as pathological, bureaucratic or generative. You will see what the DORA research says about the link between culture and delivery, learn the meaning of psychological safety and blameless review, and practise the central skill of the lesson: **assess an organisation with evidence, not opinion**.

**The problem this lesson solves:** without a way to observe culture, a team can only argue about it ("we have a great culture", "no we don't"). CALMS and Westrum give you observable signs to collect, so the discussion becomes "here is what happened, here is what it shows, here is what we can change this quarter".

## 2. Prerequisites

- [C10-L02](L02_SDLC_And_Value_Streams.md): value streams, queues and measurement, since several CALMS questions refer to them.
- [C10-L01](L01_The_Delivery_Problem_DevOps_Answers.md): hand-offs, batch size and the myths about DevOps.
- Reading a short case study and quoting from it accurately. A text editor and, for the lab, Bash with Python 3.12 or newer.

**Self-check:**

1. What is a hand-off, and why does it create waiting? (Work passes from one group to another; it joins a queue.)
2. Why is "we bought a pipeline tool, so we do DevOps" a myth? (Tools automate practices but do not create them.)
3. What does blame mean after an incident? (Treating a person as the cause instead of examining how the system allowed the error.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain each CALMS dimension with observable signs of its presence or absence.
2. Classify an organisation's culture with the Westrum typology from its behaviours around information and failure.
3. Explain psychological safety and blameless review, and why they improve reliability and delivery.
4. Produce a CALMS assessment with evidence and a prioritised list of improvements.

## 4. Conceptual explanation

### 4.1 CALMS: five lenses on a DevOps practice

**CALMS** is a framework for describing whether an organisation is doing DevOps, as opposed to merely using DevOps tools. It grew from an earlier acronym, CAMS (Culture, Automation, Measurement, Sharing), associated with Damon Edwards and John Willis, to which Jez Humble added **Lean**. It is not a standard, a certification or a maturity model with official levels: it is a checklist of five questions. Each question is answered by looking for *evidence*, meaning things that happened or exist, which you could point to.

**C: Culture.** Do the people who build the software and the people who run it share goals, trust each other and share responsibility for outcomes?

- *Signs it is present:* both groups look at the same dashboard; a developer joins an incident call without being asked; a change that fails is discussed by the whole team; nobody says "that is not our problem".
- *Signs it is absent:* two departments with different targets; handing work over a wall; people hiding mistakes; the same incident repeating because the real cause was never discussed.

**A: Automation.** Are the repetitive, error-prone steps (build, test, deploy, provision, configure) done by code rather than by hand?

- *Present:* a commit triggers a build and tests; deployment is one command or one button; servers are created from scripts; a new team member can reproduce an environment in an hour.
- *Absent:* a 31-page release document; builds made on one person's laptop; "only Dana knows how to deploy".

**L: Lean.** Do we work in small batches, limit work in progress, remove waiting and look at the whole flow from request to customer?

- *Present:* small, frequent changes; a visible board with limits; the team can say its lead time; the largest wait has a name and an owner.
- *Absent:* big quarterly releases; a pile of half-finished items; "we are all 100 percent busy and nothing ever finishes".

**M: Measurement.** Do we collect data about delivery and operations and use it to decide what to improve?

- *Present:* lead time, deployment frequency, failure rate and recovery time are known and discussed; problems are found by monitoring before customers phone; improvements are checked against numbers.
- *Absent:* the only measures are each department's own (features shipped, uptime); nobody can say how long a change takes; opinions beat data.

**S: Sharing.** Does knowledge flow across teams, and do people help each other beyond their own tickets?

- *Present:* written documentation people actually use; shared chat channels between development and operations; open incident reviews; a community of practice; inner source (internal projects that anyone in the company can contribute to).
- *Absent:* knowledge held by one or two heroes; channels shut because "engineers should file a ticket"; the architecture document is lost when its author leaves.

CALMS has limits. It does not tell you how to weigh the five dimensions, and a high score on all five does not prove good performance. Use it as a structured way to look and to start a conversation, not as a scorecard to compare companies.

### 4.2 The Westrum typology: how information flows

In 2004 the sociologist Ron Westrum published a paper proposing that organisations can be sorted into three types by how they deal with **information**: how they treat the person who brings bad news, how they share responsibility, how they react to failure and how they treat new ideas. His work grew out of studies of safety in aviation and healthcare, where the way information flows has life-and-death consequences.

| Behaviour | Pathological (power-oriented) | Bureaucratic (rule-oriented) | Generative (performance-oriented) |
|---|---|---|---|
| Cooperation | Low: people protect their territory | Modest: people stay within their department | High: cross-team collaboration is expected and rewarded |
| Messengers (people who bring bad news) | "Shot": punished or ignored | Neglected: tolerated, but little happens | Trained: encouraged to speak up |
| Responsibilities | Shirked: "not my job" | Compartmented: each unit does its own part | Shared: the mission matters more than the boundary |
| Bridging between groups | Discouraged | Allowed but treated as a hassle | Rewarded |
| Failure leads to | Scapegoating: find someone to blame | Justice: find who broke the rule | Inquiry: find out what allowed it |
| Novelty (new ideas) | Crushed | Creates problems: goes through process | Implemented |

The three labels describe **tendencies in behaviour**, not good and bad people. The same organisation can show a generative culture in one team and a bureaucratic one in another. To classify an organisation, look at **concrete behaviours** (what happened when someone raised a problem; what the incident report concluded) and ask which column the evidence fits best. Do not classify from what the organisation says about itself.

**Where the DORA research fits.** The DORA team (DevOps Research and Assessment, part of Google Cloud) has used a short survey based on Westrum's typology in its annual studies. Its reports, and the book *Accelerate* (Forsgren, Humble and Kim, 2018), report that a more generative culture, as measured by that survey, is associated with better software delivery performance and with better organisational outcomes, and later reports link it to better wellbeing for people. As with other findings of this kind, these are statistical associations from surveys, not proof that changing one thing causes another. The most defensible reading is: culture and delivery performance travel together, and the plausible mechanism is that generative cultures surface problems early and fix them.

### 4.3 Psychological safety

**Psychological safety** is the shared belief within a team that it is safe to take an interpersonal risk: to ask a question, admit a mistake, disagree with the senior person or propose something unusual, without fear of being punished or humiliated. The term was developed by the organisational researcher Amy Edmondson, whose research on work teams in the 1990s, including hospital teams, reported (in a much-cited 1999 paper) that psychological safety is linked to learning behaviour in teams. An often-quoted result from her hospital work is that teams with better working relationships *reported* more errors, which she explained by their being more willing to talk about errors; that is the point: errors that are discussed can be learned from. Google's internal "Project Aristotle" study of what makes teams effective, published on its re:Work site, named psychological safety as the most important of the dynamics it examined; treat it as one organisation's findings, not a universal ranking.

For DevOps, psychological safety matters because the system depends on **information about problems reaching the people who can fix them quickly**. The developer who spots an unsafe script, the tester who sees the checkout tests failing and the operations engineer who is unsure about a change all have information. If speaking costs them something, the information does not travel, and the organisation finds out at the worst possible time: during the outage.

Psychological safety is not niceness, it is not the absence of standards and it is not low accountability. A team can have high standards and high safety. The difference is that people are held accountable for *learning and fixing*, not for being perfect.

### 4.4 Blameless review and just culture

After an incident, an organisation can ask two very different questions.

- **"Who did this?"** The answer is a person. The corrective action is retraining, a warning or a new signature line. The underlying conditions stay unchanged, and the next person in the same position makes the same mistake. People learn that admitting an error is dangerous, so they hide errors.
- **"What allowed this to happen, and what would have caught it earlier?"** The answer is a set of conditions: a missing automated check, an ambiguous document, an alert that did not fire. The corrective actions change the system.

A **blameless review** (also called a blameless post-incident review or postmortem) is a structured meeting and written report that follows the second question. It builds a timeline, records what people knew at each moment, and looks for contributing factors. The practice is owned by the site reliability course (C22), so this lesson gives only the principle. Engineers writing about the practice, such as John Allspaw in a widely read 2012 article on Etsy's engineering blog, tied it to the idea of a **just culture** from safety research: people are not blamed for honest mistakes made in good faith inside a flawed system, but deliberate recklessness is another matter. "Blameless" does not mean "nobody is accountable"; it means the review looks for systemic causes first, and people are accountable for taking part honestly and for completing the follow-up actions.

A warning sign for a pseudo-blameless culture is a review whose conclusion is "human error" and whose corrective action is "remind everyone of the procedure". Human error is an *outcome* that needs explaining. Why was the error possible? Why was it not caught?

### 4.5 Shared ownership: you build it, you run it, with support

In 2006 Werner Vogels, the chief technology officer of Amazon, said in an interview that at Amazon "you build it, you run it": the team that builds a service is also responsible for operating it. The phrase became shorthand for **shared ownership**. The reasoning is about feedback and incentives: engineers who are woken at night by their own code write code that is easier to operate.

The phrase is easy to misuse. Handing developers a pager and nothing else is neither fair nor effective. Shared ownership needs **support**: training in operations, good tooling and dashboards, clear runbooks, a rota that is humane, and access to reliability specialists (SRE and platform teams, lessons C10-L05 and C10-L08). Without support it is overload rather than ownership. Lesson C10-L05 also covers the preconditions for sharing on-call.

### 4.6 Knowledge sharing

Sharing in CALMS covers three kinds of practice.

- **Documentation:** short, current, close to the code (in the repository, not in a forgotten wiki), including runbooks for common failures and architecture decision records that explain why something is built a certain way.
- **Inner source:** applying open-source habits inside a company. Any team can read another team's code, propose a change through a pull request and see how it is run, and the owning team reviews and merges. It reduces the hand-off tickets between teams.
- **Communities of practice:** groups across teams that share an interest, such as a testing guild or a monthly "deploy day show and tell".

A useful test for sharing is the **bus test** (sometimes called the lottery test): if the person who knows most about a system were unavailable tomorrow, what would break and who could fix it?

### 4.7 Culture change is behaviour change

Posters, value statements and one-day workshops rarely change culture, because culture is not what people say but what they do when it is costly. A change in behaviour comes from **changes in what is rewarded and what is safe**: how the last person who raised a problem was treated, what the review of the last incident concluded, what managers measure, who is promoted. Practical ways to start:

1. **Change what happens after the next failure.** Run a blameless review and publish the result. People watch what the first review does.
2. **Change a measure.** Replace two separate departmental goals with one shared measure such as lead time and change failure rate (lesson C10-L09).
3. **Make one safe, visible gesture from leaders**, such as thanking the person who raised a problem, in public.
4. **Create a shared space:** a joint channel, a joint review, a rotation where a developer spends a week with operations.
5. **Pick a small, concrete improvement** that can be done within a quarter and measure it. Big programmes that try to change "the culture" at once usually stall.

## 5. Architecture and working principles

### 5.1 The two models side by side

CALMS describes *what to look at*. Westrum describes *how information behaves*. They overlap: a generative culture is what makes Sharing and Measurement honest, because data and knowledge are not suppressed. The diagram puts the two together.

```mermaid
%% C10-D03 CALMS dimensions and the Westrum spectrum
%% Used in: C10-L03. Alt text: Left, the five CALMS dimensions (Culture, Automation, Lean, Measurement, Sharing) each with one observable sign. Right, the Westrum spectrum from pathological through bureaucratic to generative, with how each treats information, responsibility and failure.
flowchart LR
    subgraph CALMS["CALMS: five things to look for"]
        direction TB
        C1["Culture: shared goals, trust, shared ownership"]
        C2["Automation: build, test, deploy and infrastructure by script"]
        C3["Lean: small batches, limited work in progress, flow"]
        C4["Measurement: lead time, failure rate, recovery time, user outcomes"]
        C5["Sharing: documentation, open incident reviews, cross-team help"]
    end
    subgraph WESTRUM["Westrum: how information flows"]
        direction LR
        W1["Pathological<br/>power-oriented<br/>messengers punished<br/>failure: scapegoating"] --> W2["Bureaucratic<br/>rule-oriented<br/>messengers neglected<br/>failure: justice, who broke the rule"] --> W3["Generative<br/>performance-oriented<br/>messengers trained<br/>failure: inquiry, what let it happen"]
    end
    CALMS --- WESTRUM
    classDef bad fill:#fecaca,stroke:#991b1b,color:#1c1917
    classDef mid fill:#fde68a,stroke:#92400e,color:#1c1917
    classDef good fill:#bbf7d0,stroke:#166534,color:#1c1917
    class W1 bad
    class W2 mid
    class W3 good
```

*Figure C10-D03. CALMS gives five areas to inspect; the Westrum spectrum gives three patterns for how information, responsibility and failure are handled.*

How to read it:

1. On the left are the five CALMS dimensions. For each, ask: what could I point to that shows this is present or missing?
2. On the right is the Westrum spectrum, arranged from the pattern that handles information worst to the one that handles it best.
3. Pathological organisations punish messengers and look for someone to blame. Bureaucratic ones neglect messengers and look for the person who broke a rule. Generative ones train messengers and look for what allowed the failure.
4. The line joining the two groups indicates that they are used together: the Westrum pattern strongly influences how honest the CALMS evidence will be.
5. The three Westrum boxes are tendencies, not boxes into which a whole company fits neatly.

**Alt text:** CALMS dimensions listed on the left; the Westrum spectrum on the right running from pathological (red) through bureaucratic (amber) to generative (green).

### 5.2 How to assess with evidence

A good assessment is a small piece of research. Follow this procedure, which is the one the lab asks you to use.

1. **Collect evidence from several kinds of source.** Interviews tell you what people say. Documents (release calendars, incident reports) show what the organisation records. Chat logs and tickets show what people actually do. Data shows what is measured. Where the sources disagree, the disagreement is itself a finding.
2. **Record each piece of evidence as a short, exact quotation or a number**, with its source. An assertion without evidence ("they have a poor culture") is not a finding.
3. **Score each CALMS dimension on a simple scale (for example 1 to 5)** and tie every score to at least one piece of evidence. A score is a summary of the evidence, not a vote.
4. **Classify the Westrum culture from behaviours**: how messengers were treated, how failure was handled, how responsibilities were shared. Quote the behaviours.
5. **Look for contradictions and nuance.** A team may be generative while its department is bureaucratic. A strong automation score with a weak sharing score says that the knowledge sits with a few people.
6. **Prioritise improvements** by impact and feasibility within a quarter. State for each: the action, an owner, a deadline and how you will know it worked.

A useful rule: every improvement should be *doable within one quarter by people who are present* and have a *measure* attached. "Improve the culture" is not an action. "Hold a blameless review of the next incident and publish it to both departments within 45 days" is.

### 5.3 Pitfalls of assessments

- **Self-reporting bias.** People describe the culture they wish they had. Cross-check what they say with what the records show.
- **Leader-only views.** Managers and engineers often experience the culture differently; interview both, separately.
- **Scorecard thinking.** A number encourages comparison between teams and can start the very blame culture you are trying to remove. Use scores to focus improvement, not to rank teams.
- **Over-reading a single anecdote.** One chat message is evidence of one moment. A pattern over several sources is much stronger.
- **Fix-it-all lists.** Ten improvements of equal weight is a plan for none of them. Choose three.

## 6. Real-world engineering examples

These are illustrative scenarios unless a public source is named.

**Example 1: the hidden failing tests (scenario).** A tester tells a team lead that the checkout tests fail on every release, and is told to log it in the defect tool, where it joins 200 other defects. Nothing happens. Behaviour: the messenger is neglected, not punished. Westrum reading: bureaucratic. The improvement is not to scold the lead but to give failing tests an owner and a time limit, and to make the failure visible on a shared dashboard.

**Example 2: the closed channel (scenario).** Operations and development engineers open a shared chat channel and use it for three weeks. A director closes it because "engineers should file a ticket". Evidence for Culture (shared goals absent) and Sharing (knowledge is made to travel through a slow channel). The cost of the closure is invisible, so it is worth stating: every question that used to take a minute now takes a ticket and a day.

**Example 3: a blameless review that works (scenario).** After an outage caused by a missing configuration setting, a team writes: "The setting was changed in a developer's environment and not recorded, because configuration is edited by hand. We have no check that compares environments." Actions: store configuration in the repository, and add an automated comparison in the pipeline. Nobody is named as the cause. Six months later the check catches a similar drift before release. Compare this with the pseudo-blameless response in lesson C10-L01 section 6.

**Example 4: public research (hedged).** The DORA reports are the most cited public source for the claim that a generative culture is associated with better delivery performance. We cite them as evidence for an association measured in surveys; we do not claim that any particular company reached any particular result by changing its culture.

## 7. Technical demonstration

A culture assessment is mostly reading and judging, but you can make parts of it systematic. The script below holds a six-statement survey (written in the spirit of Westrum's three questions, in our own words and not the DORA survey text), summarises the answers, and prints a CALMS profile with one piece of evidence per score. Save it as `calms_demo.py`.

```python
"""A tiny CALMS and Westrum-style profile calculator (C10-L03). Python 3 standard library only.
It does not classify a culture from a number: there is no official cut-off. It shows where to look."""
import statistics

# 1 = strongly disagree ... 7 = strongly agree. Six statements written in the spirit of Westrum's three
# questions (information, responsibility, failure and novelty). Answers from five team members.
STATEMENTS = [
    "Information is actively sought, even when it is unwelcome",
    "People who bring bad news are thanked, not punished",
    "Responsibility for results is shared across teams",
    "Collaboration between teams is encouraged and rewarded",
    "When something fails we look for what let it happen",
    "New ideas are welcomed and tried",
]
ANSWERS = [  # one list per respondent, one score per statement
    [3, 2, 3, 3, 2, 3],
    [4, 3, 2, 3, 2, 4],
    [3, 3, 3, 2, 3, 3],
    [2, 2, 3, 3, 2, 3],
    [4, 3, 2, 4, 3, 3],
]

per_statement = [statistics.mean(r[i] for r in ANSWERS) for i in range(len(STATEMENTS))]
for text, mean in zip(STATEMENTS, per_statement):
    print(f"{mean:4.1f}  {text}")
overall = statistics.mean(per_statement)
print(f"\noverall mean {overall:.2f} of 7")
lowest = sorted(zip(per_statement, STATEMENTS))[:2]
print("lowest two statements: " + "; ".join(t for _, t in lowest))
print(f"respondent range {min(statistics.mean(r) for r in ANSWERS):.2f} to {max(statistics.mean(r) for r in ANSWERS):.2f}")

# A CALMS profile: one score (1 to 5) and one piece of evidence per dimension
CALMS = {
    "Culture": (2, "Developers throw code over the wall"),
    "Automation": (2, "Releases are built on a laptop"),
    "Lean": (2, "A finished feature waits for the monthly release"),
    "Measurement": (1, "Nobody tracks the time from commit to production"),
    "Sharing": (3, "A wiki exists but nobody updates it"),
}
print()
for name, (score, evidence) in CALMS.items():
    print(f"{name:<12}{'#' * score}{'.' * (5 - score)} {score}/5  evidence: {evidence}")
weakest = min(CALMS, key=lambda k: CALMS[k][0])
print(f"\nlowest score: {weakest}")
```

Run it (Bash, macOS or Linux terminal; on Windows use `py` or `python`):

```bash
python3 calms_demo.py
```

Expected output:

```text
 3.2  Information is actively sought, even when it is unwelcome
 2.6  People who bring bad news are thanked, not punished
 2.6  Responsibility for results is shared across teams
 3.0  Collaboration between teams is encouraged and rewarded
 2.4  When something fails we look for what let it happen
 3.2  New ideas are welcomed and tried

overall mean 2.83 of 7
lowest two statements: When something fails we look for what let it happen; People who bring bad news are thanked, not punished
respondent range 2.50 to 3.17

Culture     ##... 2/5  evidence: Developers throw code over the wall
Automation  ##... 2/5  evidence: Releases are built on a laptop
Lean        ##... 2/5  evidence: A finished feature waits for the monthly release
Measurement #.... 1/5  evidence: Nobody tracks the time from commit to production
Sharing     ###.. 3/5  evidence: A wiki exists but nobody updates it

lowest score: Measurement
```

What to notice:

- The script deliberately **does not label the culture** from the mean. There is no official cut-off that turns a survey average into "pathological" or "generative", and inventing one would be false precision. What the numbers do is show where to look: here, how failure is handled and how bad news is received are the lowest-scored statements, so those are the behaviours to inspect in incident reports and chat history.
- Five respondents is far too few to treat the averages as results. A real survey needs enough respondents, anonymity and follow-up conversations.
- Every CALMS score carries evidence. A row with a score and no evidence is the thing an assessment must not contain; the lab's checker enforces it.

**Common errors.** `ModuleNotFoundError` should not occur: only `statistics` from the standard library is used. A `SyntaxError` near a quotation mark usually means a quote was altered when you copied the code (a word processor turns straight quotes into curly ones); paste the script as plain text.

## 8. Hands-on lab

**C10-LAB03: CALMS assessment of a case organisation** (tier: local, free, about 90 minutes). Full instructions: `labs/LAB03_CALMS_Assessment_Of_A_Case_Organisation/README.md`.

Summary: you read a case file for a fictional retail company, Northgate Home & Garden: interview notes, a release calendar, an incident report and chat excerpts. You score the five CALMS dimensions with an exact quotation as evidence for each, classify the Westrum culture with quoted behaviours, and write three or more improvements that can be done within a quarter, each with an owner, a deadline and a measure. `check.sh` verifies that every quotation really appears in the case file and that each improvement is complete. A person reviewing with the rubric in the README judges the quality of your reasoning.

Quick start (Bash):

```bash
cd labs/LAB03_CALMS_Assessment_Of_A_Case_Organisation
bash setup.sh        # creates ~/c10-lab03 with the case file and answer templates
# read ~/c10-lab03/case_file.md; fill in scores.csv, westrum.md and improvements.csv
bash check.sh        # PASS/FAIL lines; exits non-zero on any failure
```

If you get stuck, `bash solution.sh` writes a reference assessment; use it after your own attempt. `bash cleanup.sh` removes the working folder.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| The assessment says "culture: poor" with nothing behind it | Opinion presented as a finding | Attach an exact quotation or a number with its source to every score |
| Everything scores 3 | Avoiding judgement, or too little evidence | Go back to the sources; a real organisation rarely scores the same on all five |
| The Westrum label comes from how the company describes itself | Self-image instead of behaviour | Classify from what happened to messengers and after failures |
| Improvements like "improve communication" | Not actionable | State the action, owner, deadline and a measure |
| Ten improvements of equal weight | No priority | Choose three that fit in a quarter |
| The review of an incident ends with retraining one person | Justice-style response (bureaucratic) | Ask what allowed the error and what would have caught it |
| "Blameless" used to mean no accountability | Misreading | Blameless reviews look for systemic causes first; people remain accountable for honest participation and follow-up |
| Culture programme made of posters and a workshop | Culture change treated as messaging | Change a behaviour, a measure or a reward and watch what happens next |
| The lab check fails with `evidence must be a quotation of at least 25 characters` | Evidence was paraphrased or too short | Copy a sentence from the case file exactly, including punctuation, between double quotes if it contains commas |

**Debugging the lab check.** `scores.csv` is a CSV file: if your quotation contains a comma, surround the whole evidence cell with double quotes. `westrum.md` needs a line `classification: bureaucratic` (or one of the other two words) and at least two exact quotations in double quotes of 25 or more characters. If a quotation is rejected, copy it again directly from `case_file.md`; line breaks and curly quotes are the common cause.

## 10. Best practices

- **Observe behaviour, not slogans.** Ask "what happened the last time...?" rather than "do you value...?".
- **Triangulate** between interviews, documents, chat history and data.
- **Quote exactly** and record the source of each piece of evidence.
- **Pick a small number of improvements** that fit in a quarter, each with an owner, a date and a measure.
- **Start with the next incident.** Make the first blameless review a good one, and publish it.
- **Give leaders a visible role:** responding well to bad news is a behaviour that others copy.
- **Pair responsibility with support.** Shared ownership needs training, tooling and a humane rota.
- **Keep scores private to the improvement work.** Do not use them to rank teams.
- **Re-assess after a quarter** with the same questions and compare evidence, not impressions.

## 11. Knowledge check

Answers are in `exercises/L03_answers.md`.

1. **(Multiple choice)** In CALMS, which dimension asks whether the team can say its lead time and failure rate?
   a) Culture  b) Automation  c) Measurement  d) Sharing

2. **(Multiple choice)** In the Westrum typology, what does a bureaucratic organisation typically do after a failure?
   a) looks for someone to blame  b) looks for who broke the rule  c) looks for what allowed the failure  d) ignores it completely

3. **(Conceptual)** Give one observable sign of presence and one of absence for each of: Automation and Lean.

4. **(Conceptual)** What is psychological safety, and why does it help reliability? Include one sentence on what it is not.

5. **(Scenario)** After an outage, the review concludes: "An engineer entered a wrong value. Corrective action: remind all engineers to double-check values." Say which Westrum behaviour this shows, what is missing and rewrite one corrective action that changes the system.

6. **(Scenario)** A manager says, "We have a generative culture; we say so in our values statement." Describe three kinds of evidence you would look for, and why the statement alone is not evidence.

7. **(Scenario)** The development director closes a shared chat channel between development and operations: "engineers should file a ticket". Name two CALMS dimensions affected and the likely effect on lead time.

8. **(Conceptual)** "You build it, you run it" needs support to work. List four kinds of support and say what goes wrong without them.

9. **(Conceptual)** What do the DORA reports say about the relationship between a generative culture and delivery performance, and what should you be careful not to conclude?

10. **(Practical)** Take any team you know (or the Northgate case). Write one improvement that can be done within a quarter, with an owner, a deadline and a measure of success.

## 12. Practical assignment

**Scenario.** The new head of engineering at Northgate Home & Garden (the lab's fictional company) asks for a short assessment she can use in her first month. Complete **C10-LAB03**.

**Requirements.**

1. `scores.csv` has exactly five rows (culture, automation, lean, measurement, sharing), each with a whole-number score from 1 to 5 and an exact quotation from the case file of at least 25 characters as evidence. No two rows cite the same quotation, and the scores are not all equal.
2. `westrum.md` gives a classification (`pathological`, `bureaucratic` or `generative`) and at least two exact quotations that support it, each tied to a Westrum behaviour (messengers, responsibilities, failure, bridging or novelty).
3. `improvements.csv` has at least three improvements across at least two CALMS dimensions. Each has an action of at least 8 words, an owner, a number of days from 1 to 90 and a measure of at least 4 words.
4. A one-paragraph note (120 to 200 words) at the end of `westrum.md` explains in plain language which single improvement should come first and why, and what you would look for after a quarter to see whether it worked.
5. `bash check.sh` prints PASS for every check.

Acceptance: all `check.sh` checks pass and a reviewer using the rubric in the lab README scores at least 12 of 16. Hints: `exercises/L03_hints.md`. Reference solution: `exercises/L03_solution.md`.

## 13. Lesson summary

- CALMS is a five-question lens on a DevOps practice: Culture, Automation, Lean, Measurement, Sharing. It is a checklist to look with, not a standard or a maturity model.
- The Westrum typology sorts cultures by how they handle information: pathological (messengers punished, scapegoating), bureaucratic (messengers neglected, justice) and generative (messengers trained, inquiry).
- DORA research reports an association between a generative culture and better delivery and organisational outcomes. It is a statistical association from surveys, not proof of cause.
- Psychological safety (safe to speak up, ask and admit mistakes) lets information about problems reach people who can fix them.
- Blameless review asks what allowed a failure and what would have caught it, and changes the system. It does not remove accountability.
- Shared ownership (you build it, you run it) needs support to be sustainable.
- Culture change is behaviour change: change what happens after a failure, what is measured and what is rewarded, not the posters.
- A good assessment uses evidence (quotations and numbers) from several sources and ends with a small number of concrete improvements, each with an owner, a deadline and a measure.

**Next:** C10-L04 covers the principles of flow, feedback and continual learning, with a simulation of work in progress and batch size.

## 14. Further learning

All optional.

- **DORA capabilities catalog and metrics** (DORA, Google Cloud): includes capabilities on generative organisational culture and learning culture. https://dora.dev/capabilities/
- **DORA research programme and annual reports** (DORA, Google Cloud): the long-running research; reports are free and some downloads need a form. https://dora.dev/research/
- **Atlassian DevOps Guide** (Atlassian): an accessible overview of DevOps culture and team practices; it references the vendor's own tools. https://www.atlassian.com/devops
- **The Phoenix Project** (Gene Kim, Kevin Behr and George Spafford, IT Revolution): a paid novel about the culture problems in this lesson. https://itrevolution.com/product/the-phoenix-project/
