---
id: C10-L11
course: C10
module: C10-M5
title: Anti-patterns and how organisations improve
level: intermediate
type: mixed
estimated_minutes: 120
prerequisites: [C10-L10]
environment: local
cost: "Free"
tools: ["A text editor", "Bash (only for the optional structural check and the data commands)", "A web browser for one public case study from the reading list"]
diagrams: []
labs: [C10-LAB11]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Anti-patterns and how organisations improve

## 1. Lesson introduction

Two years ago, a fictional insurer, Northgate Mutual, decided it was too slow. Its leaders bought a modern CI/CD platform, created a "DevOps team" of nine people to run it, introduced on-call for developers, and asked every team to report deployments to production each month. Two years later, 28 of its 61 applications run on the new platform. Releases take longer than before: from 41 days between commit and production to 51. Incidents are more frequent, and a few engineers are exhausted. The leadership team asks: "We did everything the books said. What went wrong?"

Almost nothing in that story is a technical failure. Every action had a plausible rationale, and each one copied the *form* of a DevOps practice without the *function* behind it. A platform without a goal, a team that guards the platform, a policy that approves everything without reading it, an on-call rota without runbooks, and a scoreboard that rewards the wrong behaviour. These recurring shapes are **anti-patterns**: common responses to a problem that look reasonable and make things worse.

This lesson gives you a catalogue of anti-patterns, a method for diagnosing them from evidence (not from impressions), and a method for planning improvement that does not become yet another large programme. You will also learn to read other organisations' public engineering write-ups critically, because the temptation to copy what a famous company did is itself one of the anti-patterns.

**The problem this lesson solves:** after learning what good looks like, how do you recognise what is going wrong in a real organisation, explain it in terms leaders accept, and propose something that will actually help within a quarter?

## 2. Prerequisites

- [C10-L10](L10_Flow_Metrics_Maturity_And_Measurement_Pitfalls.md): flow metrics, vanity metrics, measurement bugs.
- C10-L02 (value streams, flow efficiency, constraints), C10-L03 (CALMS, Westrum), C10-L05 (team structures, the DevOps silo), C10-L08 (change approval, CAB versus peer review).

**Self-check:**
1. What is a constraint in a value stream, and why does improving anything else first not shorten the whole flow?
2. In the Westrum typology, what does a generative culture do with bad news?
3. Why does the DORA research suggest a heavyweight change approval board does not improve stability?

## 3. Learning objectives

After this lesson you will be able to:

1. **Recognise** common DevOps anti-patterns from their symptoms in an organisation.
2. **Analyse** a public engineering case study for the practices and conditions behind its results, using a standard template.
3. **Diagnose** the root causes of slow, risky delivery in a case organisation from evidence.
4. **Write** a prioritised 90-day improvement plan with small experiments, measurable targets and a review cadence.

## 4. Conceptual explanation

### 4.1 What an anti-pattern is, and how to use a catalogue

An **anti-pattern** is a solution that people adopt repeatedly because it looks sensible locally, but that produces worse results than the problem it was meant to solve. A catalogue is useful in three ways: it gives names so that people can talk about a problem without blaming each other, it lists symptoms you can look for, and it points to a better alternative. It is not a diagnosis machine: real organisations show combinations, and the same symptom can have different causes. Use the catalogue as a list of hypotheses and then test them against evidence.

For every anti-pattern below, the structure is the same: **symptoms** you can observe, **why it happens**, and **what to do instead**.

### 4.2 Four anti-patterns about intent and structure

**Anti-pattern 1: tool-first transformation.** The organisation begins by buying or building a platform ("we are implementing the pipeline tool") instead of beginning with an outcome ("changes should reach customers within a week").

- *Symptoms:* the objective is phrased as an activity ("roll out the platform"); progress is reported as applications migrated or licences used; delivery time and failure rate do not change; the number of tools grows.
- *Why:* tools are visible, purchasable and finite; behaviour and flow are none of those. A purchase feels like progress and has a budget line.
- *Instead:* start from a value stream and its constraint (section 4.5), set a target for an outcome metric, and adopt tools only where they remove that constraint.

**Anti-pattern 2: a separate "DevOps team" (the silo that renames the wall).** Development and operations still do not talk, but now a third group stands between them and owns the pipelines.

- *Symptoms:* a request queue for pipeline changes measured in weeks; only one team may change the pipeline; developers cannot see or fix their own deployment failures; the DevOps team is overloaded and everyone else waits.
- *Why:* it looks like a quick way to get capability. But the hand-off between dev and ops is still there, now in the form of tickets for the new team.
- *Instead:* aim for a platform team that offers a self-service product (C23), with application teams able to propose and make changes to their own pipelines, and an enabling team that spreads skills, as in C10-L05. Success means the DevOps team is not in the critical path of everyday changes.

**Anti-pattern 3: automating a broken process.** The existing steps, including manual approvals, manual testing and waiting for release windows, are faithfully turned into pipeline stages.

- *Symptoms:* a pipeline with a build that takes minutes and a manual approval that takes days; a "pipeline" that exists to produce paperwork; automation that makes each step faster but leaves the lead time unchanged (the arithmetic of flow efficiency: speeding up a 1 percent step does nothing).
- *Why:* automation is easier to justify than redesigning a process that people own. Whoever automates the step usually does not own the step before and after it.
- *Instead:* map the value stream first, remove or shrink waiting steps, and only then automate what is left. Ask for each manual step: what risk does this control, and can an automated check or peer review control it as well?

**Anti-pattern 4: hero culture.** A few people save the day, repeatedly. The organisation praises them, and their knowledge never spreads.

- *Symptoms:* the same two names appear on most incident records; "ask the one person who knows" is the documentation; people take on-call whenever it is hard; the heroes are overworked and cannot take holidays; improvements are never made because the hero fixes it again.
- *Why:* heroics are visible and rewarded; prevention is invisible. Organisations without runbooks or shared ownership depend on individuals by default.
- *Instead:* treat concentration of incident resolution as a risk measure. Pair others with the heroes, write runbooks while fixing, rotate on-call responsibly, and recognise the work that makes incidents boring. (This is a systems problem, not a flaw in the people: it should never be framed as blame.)

### 4.3 Four anti-patterns about control and borrowing

**Anti-pattern 5: metrics as weapons.** Delivery metrics are used to compare and rank teams, to set individual targets, or to justify penalties.

- *Symptoms:* ranked scoreboards; teams argue about definitions; numbers improve while customers' experience does not; people hide incidents or split changes to move the number (Goodhart's law, C10-L09).
- *Instead:* publish metrics to teams, not about them (C10-L10): team trends against the team's own past, definitions published, no individual metrics.

**Anti-pattern 6: change advisory board theatre (CAB theatre).** A change board meets regularly, reads out change requests, and approves almost all of them without the information needed to judge risk.

- *Symptoms:* an approval rate near 100 percent; developers do not attend; a form with no questions about testing or monitoring; weekly cycles that delay urgent changes and encourage batching (changes wait for the next meeting, then travel together); more risk per release, not less.
- *Why:* the board was meant to reduce risk; it can only slow, because it lacks information and cannot see the code. Its existence satisfies an audit expectation and everyone fears removing it.
- *Instead:* DORA's research reported that external change approval was associated with slower delivery without better stability, and found peer review and automated checks in the pipeline to be better controls (C10-L08). Check the current report on dora.dev for the exact wording. Keep review for high-risk, rare changes. Use pipelines to produce the audit trail, which auditors usually accept when it is evidence-based.

**Anti-pattern 7: "you build it, you run it" without support.** Developers are put on call for their services, with no training, no runbooks, no observability and no reduction in their other workload. The slogan is borrowed; the support is not.

- *Symptoms:* developers paged for services they do not know how to debug; escalations to the same experts (see hero culture); burnout and attrition; low confidence in handling incidents in a survey.
- *Why:* the slogan is cheap, and the support (runbook templates, observability, coaching, a platform that makes running easy) is not.
- *Instead:* "you build it, you run it, **with support**": a platform that makes operating easy, shared on-call preconditions (C10-L05), blameless reviews that produce improvements, and workload that reflects on-call time.

**Anti-pattern 8: cargo-culting big tech.** The organisation copies practices from a famous company's blog post (microservices, a particular branching model, a particular tool, a particular rotating team structure) without the conditions that made them work there.

- *Symptoms:* the justification for a practice is "company X does it"; the practice is introduced into a context that differs in scale, regulation, team size or skills; the benefits claimed in the source do not appear.
- *Why:* success stories travel and the context does not. Public write-ups seldom describe the preconditions, the failures, or the years of preparation.
- *Instead:* use sources as hypotheses, run a small experiment, and ask the transferability question (section 4.6) before copying.

A summary table you can use during diagnosis:

| Anti-pattern | The quick test | First question to ask |
|---|---|---|
| Tool-first | Is there a target for an outcome, or only for adoption? | What would we measure if the tool disappeared tomorrow? |
| DevOps silo | Who is in the critical path of a pipeline change? | Can an application team change its own pipeline? |
| Automating a broken process | How long are the manual queues compared with the build? | What risk does each manual step control? |
| Hero culture | Share of incidents resolved by the top two people | If those two were away, what would happen? |
| Metrics as weapons | Are numbers ranked or tied to targets? | Who sees the metrics first? |
| CAB theatre | Approval rate, time to approval, information on the form | What did the board reject last year, and why? |
| YBIYR without support | Do on-call people have runbooks and dashboards? | What does the team say about on-call confidence? |
| Cargo-culting | Is "X does it" the reason? | What is true at X that is not true here? |

### 4.4 The J-curve of transformation

When an organisation changes how it works, results often get worse before they get better. People learn new tools and habits, old and new processes run in parallel, and for a while the organisation pays for both. Plotted over time, performance dips and then rises: the **J-curve**. It is a common observation in change management rather than a precise law, and its depth and length vary with the size of the change.

The J-curve matters for two reasons. First, it is the reason a leader who judges the programme after two months may cancel the very change that would have worked. Second, it is the reason that "no improvement after two years" (Northgate's situation) is a different and more serious diagnosis: the curve should have turned. If it has not, either the change has not reached the constraint (a tool-first programme can run for years without touching the value stream), or the organisation keeps restarting before the curve can turn.

Practical consequences: **make changes small enough that the dip is shallow**, measure continuously so that you can distinguish a dip from drift, and tell leaders in advance what a temporary dip looks like and when you will review.

### 4.5 Start from a value stream and a constraint

Every improvement plan starts with where the time and the risk are. From C10-L02, the method is:

1. **Map** the value stream of a real change, from request to running in production, with timestamps rather than opinions.
2. **Measure** process time, wait time, lead time and flow efficiency.
3. **Find the constraint**: the step with the longest queue or the lowest capacity relative to the flow. Improvements elsewhere do not shorten the whole, and often just move the queue (a faster build fills the review queue).
4. **Improve the constraint**, preferably with a small experiment, and measure again. The constraint will move; repeat.

When the data cannot yet say where the time goes, the first action of a plan is to find out. Northgate's dossier shows this clearly. Its pipeline statistics list an 8-minute build, an 84-hour median wait for manual approval and a 76-hour manual regression test. These are only a fraction of the 51-day median from commit to production. Honest diagnosis says: "we have identified three queues that matter; we do not yet know where the rest of the time goes; the first 30 days will map two applications to find it".

### 4.6 Reading public engineering write-ups critically

Public engineering blogs, conference talks and postmortems are a rich source of ideas, and they are written by people with incentives: to recruit, to reassure customers, to explain an outage, to promote a product. Read them as evidence with limitations.

Questions to ask:

1. **Survivorship.** What happened to the teams or projects that tried the same thing and did not succeed? We read the posts of the ones who did.
2. **Context.** How large is the organisation and the team? What is the product, the regulatory setting, the skill level, the age of the system? What did leadership give them (time, budget, headcount)?
3. **Measurement.** What numbers are given, measured how, over what period? Are there baselines? Is the claim an observation or an opinion ("customers noticed")?
4. **Missing cost.** Where is the investment: time spent, people borrowed, the quarter without feature work, things that were abandoned?
5. **Incentive.** Who wrote it, and why? A postmortem is written by the organisation that had the outage; a vendor's case study is a marketing document.
6. **Recency and dependence.** Does it describe a design that has changed since? Does it depend on a product that is not available to you?

**The case study analysis template** used in this course has five parts and a source line:

| Part | Question |
|---|---|
| Source | Title, publisher, date, URL |
| Context | Who, how big, which system, which constraints (at least two facts that could change the result) |
| Problem | What was going wrong, in the evidence given |
| Practice | What exactly changed? Name practices, not tools |
| Evidence | What numbers or observations support the claimed result, who measured, what is missing |
| Transferability | Which conditions would have to hold in another organisation; where would you start |

The last part is where the value is. "Transferable" usually means "the practice might help, if you first establish these three preconditions", and "start with a small experiment" is the safe conclusion.

### 4.7 Improvement plans: small experiments, measurable targets, review cadence

A 90-day plan is not a roadmap for a transformation; it is a sequence of experiments with decisions between them. Elements of a good plan:

- **A constraint-driven focus**: the plan is about the one or two constraints you found, not about every anti-pattern you spotted. Prioritise by effect on the constraint and by how cheap and reversible the action is. A list of seven anti-patterns becomes three actions.
- **Small experiments**: each action is a hypothesis with a scope (two applications, one team), a duration (two to four weeks), a measure and a decision rule. "We believe that replacing CAB review with peer review plus pipeline checks for low-risk changes in two applications will reduce median time to approval below one day without raising the change fail rate. We will run it for four weeks and extend it if both hold."
- **Measurable targets with baselines**: "reduce time to approval from 6.5 days to under 1 day" can be checked; "improve collaboration" cannot.
- **A review cadence**: a short, regular review (for example every two weeks) with the people doing the work and an executive sponsor, with the explicit options to continue, widen, change or stop an experiment.
- **No-regret first moves**: things that do not require permission and expose problems, for example mapping the value stream, publishing the data, starting blameless reviews of the next incident.
- **Phases**: days 1 to 30 to see the flow and make cheap changes; days 31 to 60 to attack the queues the data identified; days 61 to 90 to re-measure and decide what to widen.
- **Things not to do yet**: a good plan names what it is not doing, and why (for example no new tool purchase until the constraint is understood).

The **improvement kata** (target condition, current condition, obstacles, next experiment, reflect) from C10-L04 is the same loop at team scale.

### Key terms

- **Anti-pattern**: a common response to a problem that looks reasonable and makes things worse.
- **Tool-first transformation**: adopting tools before defining the outcome and constraint.
- **DevOps silo**: a separate team that owns the pipeline and becomes a hand-off point.
- **CAB theatre**: change approval that adds delay without information.
- **Hero culture**: dependence on a few individuals who repeatedly rescue the system.
- **Cargo-culting**: copying the visible form of another organisation's practices without their conditions.
- **J-curve**: performance dips during a change before improving.
- **Survivorship bias**: judging by the successes we can see and ignoring those that failed quietly.
- **Transferability**: how far a result will hold in a different context.
- **Experiment**: a bounded change with a hypothesis, a measure and a decision rule.

## 5. Architecture and working principles

Diagnosing an organisation follows a repeatable path from symptoms to experiments. Keep the steps separate, because most bad diagnoses jump from the first symptom to the favourite solution.

```text
 symptoms          evidence                 patterns                 constraint            experiments            review
 ---------------   ----------------------   ---------------------    ------------------    -------------------    ------------------
 "slower, more  -> surveys, pipeline stats, -> candidate anti-       -> where does the     -> 3-5 small, scoped,   -> every two weeks:
  outages"          org chart, policies,      patterns (hypotheses)     time and risk go?     measured, reversible    continue, widen,
                    incident records                                    (value stream)        changes with targets    change or stop
```

Principles:

1. **Evidence before pattern.** Each anti-pattern claim cites at least two independent pieces of evidence (a survey item and a policy clause, a statistic and an org-chart fact). One anecdote is a lead, not a finding.
2. **Systems, not people.** Describe decisions, incentives and structures. "The policy requires all changes to wait for Thursday" is a finding; "the board does not care" is not.
3. **Quantify where you can, and say when you cannot.** If the evidence does not explain where the time goes, say so and make mapping the first action.
4. **Fewer, bigger-leverage actions.** A diagnosis can list seven anti-patterns; a plan should have a handful of actions aimed at the constraint.
5. **Experiments are reversible by design**: scope them small and write the stop condition.

## 6. Real-world engineering examples

These are illustrative scenarios, not accounts of real companies.

**The platform that nobody could use.** An organisation spends a year building a sophisticated deployment platform, with a central team operating it. Adoption is measured by the number of applications migrated. A review finds that application teams cannot change their own pipeline steps and queue behind the central team for a median of four weeks. The leadership team changes the objective from "migrate applications" to "median time from commit to production for the pilot applications under 30 days", and gives pilot teams permission to propose changes by pull request. Adoption becomes a consequence, not a target.

**The board that approved everything.** A change board reviews 1,300 requests in two years and rejects none. Asked why, a member says "we only see the form". The organisation runs a four-week experiment for two low-risk applications: changes that pass the pipeline's checks and a peer review go to production with a record linked to the pull request; the board is told afterwards. Change fail rate and time to production are tracked; neither gets worse, and median time to approval falls from days to hours. The board keeps reviewing infrequent high-risk changes, where its questions add information.

**The famous architecture.** A team reads a widely shared engineering post about splitting a system into many small services, and decides to do the same. The post does not mention the number of engineers, the investment in tooling over the previous years, or the teams that decided against it. Six engineers end up operating thirty services, and recovery times rise. The post was accurate; the *transfer* was the mistake. An analysis with the case template would have flagged Context and Transferability as the places to look, and an experiment on one service would have been the sensible first step.

## 7. Technical demonstration

This demonstration works the Northgate Mutual dossier from C10-LAB11 by hand: it uses a few Bash commands to get numbers out of the data, then turns evidence into findings, then practises the case study template on a fictional post. Commands run in Bash (Linux, macOS, or Git Bash on Windows). The dossier is fictional; the outputs below came from running the commands on it.

### 7.1 Get numbers out of the evidence

```bash
cd LAB11_Diagnose_The_Stalled_Transformation && bash setup.sh      # copies the dossier to ~/c10-lab11
cd ~/c10-lab11/dossier
column -s, -t pipeline_stats.csv | sed -n '1p;2p;$p'
```

```text
month    applications_total  applications_on_new_pipeline  median_build_minutes  median_hours_waiting_for_manual_approval  median_hours_manual_regression_test  deployments_to_production  median_days_commit_to_production
2024-11  61                  4                             14                    52                                        70                                   38                         41
2026-11  61                  28                            8                     84                                        76                                   42                         51
```

(`sed -n '1p;2p;$p'` prints the header, the first row and the last row; on a narrow terminal the lines wrap.) Reading across: in two years the number of applications on the new pipeline went from 4 to 28 of 61 (46 percent), and the build got faster (14 to 8 minutes), but the median wait for manual approval went from 52 to 84 hours, manual regression from 70 to 76 hours, deployments per month stayed flat at 38 to 42, and the median days from commit to production rose from 41 to 51. Faster automation, slower delivery: the signature of automating around a broken process.

```bash
cut -d, -f5 incidents.csv | sort | uniq -c        # was the incident caused by a change?
cut -d, -f6 incidents.csv | sort | uniq -c        # who resolved it?
```

```text
      1 caused_by_change
      3 no
     13 yes
```
```text
     10 engineer-A
      5 engineer-B
      1 engineer-C
      1 resolved_by
```

(The `caused_by_change` and `resolved_by` lines are the CSV headers.) Of 16 incidents in 2026, 13 (81 percent) were caused by a change. Two people resolved 15 of the 16, and one of them, engineer-A, resolved 10 (62.5 percent). Describing engineer-A as the problem would be wrong. The finding is about the organisation: it has concentrated incident knowledge in a way that is both a risk and a likely source of strain.

### 7.2 Turn evidence into findings

Take one anti-pattern, CAB theatre, and build the finding with the evidence IDs:

```text
### AP-4: CAB theatre
Evidence: C7 (1,312 of 1,312 requests approved, none rejected, 6.5 days median to approval),
          C3 (developers do not attend), C8 (the form has no field about testing or verification),
          S5 (17 percent of the 184 survey respondents understand the board's questions),
          I09 and I15 (releases of 41 and 38 changes bundled after approval backlogs).
Reading:  the board adds delay and batch size and no information; large batches then fail more.
```

Check the quality criteria of a finding. It cites at least two independent kinds of evidence (a policy, statistics, a survey, incident records). It describes a mechanism (the weekly cycle encourages bundling, bundling raises risk per release). It uses system language. It does not claim more than the evidence shows: the dossier does not tell you *why* the board never rejects a change; it shows only that it never has.

Do the same for the other six anti-patterns the dossier supports (the reference file `files/reference/anti_patterns.md` lists seven; read it after you have written your own).

### 7.3 Name the constraint, honestly

Add up what the dossier explains of the 51-day median: 84 hours of approval wait (3.5 days), 76 hours of manual regression (3.2 days) and a 6.5-day median to CAB approval give at most about 13 days, and the approval figures may overlap, so the true total could be lower. The 8-minute build is negligible. **At least 38 days of the 51 are not explained by the dossier.** Candidates are queues waiting for the DevOps team, bundled releases and freezes (I06, I09, I15 suggest bundling), but the data does not say. A defensible diagnosis therefore says: the visible constraint is waiting; the plan must start by mapping the value stream for two applications to find where the rest of the time goes. This is a more useful outcome than confidently naming the CAB as the cause.

### 7.4 Write the plan as experiments

A fragment of the reference plan (the full file is `files/reference/plan_90_days.md`):

```text
## Days 1-30: see the flow and stop the worst batches
- Map the value stream for two applications (claims-portal and policy-quote) from pipeline and CR timestamps.
  Target: both maps published, with lead time and flow efficiency computed, by day 15.
- Replace the CAB review for the lowest risk class of change with peer review plus the pipeline's
  automated checks, for those two applications only.
  Target: median submission-to-approval below 1 day (from 6.5 days, C7).
```

Each action has a scope (two applications), a numeric target with a baseline and a source, and the plan has a review cadence. It does not buy a tool.

### 7.5 Practise the case study template

The dossier folder includes `practice_blog_post.md`, an invented post called "How we made deployments boring". Its claims: checkout went from fortnightly to daily by adopting trunk-based development, a shared pipeline and feature flags and deleting staging; change fail rate "fell from painful to rare". Using the template:

```text
Source:  "How we made deployments boring", Harbour Retail Engineering (fictional practice post)
Context: eight engineers who have worked together six years; one service with two dependencies;
         a full quarter free of feature work; an operations colleague moved into the team.
Problem: shipped once a fortnight; no measurements of the pain, only the word "painful".
Practice: trunk-based development, a single shared pipeline, feature flags, removing the staging environment.
Evidence: no numbers: no deployment counts, change fail rate, recovery times, or period. "Customers noticed"
         is unmeasured. Three other teams that tried the same approach are mentioned only to say they
         are not discussed (a survivorship warning).
Transferability: needs a stable, experienced team, protected time, an embedded operations person and few
         dependencies; deleting staging is risky without feature flags and fast rollback.
```

Notice what the analysis does *not* conclude: it does not say the post is wrong. It says the evidence is thin and the conditions are specific, so the sensible reading is "a hypothesis worth a small experiment".

## 8. Hands-on lab

**Lab C10-LAB11: Diagnose the stalled transformation** (local, Free, starts from a broken environment). Start from the symptom: Northgate Mutual's releases are no faster two years after the tool purchase and outages have increased. From the dossier (survey, pipeline statistics, org chart, change policy, incident list), identify at least four anti-patterns with cited evidence and write a 90-day plan with targets. Separately, analyse one public case study from the course reading list with the template. The scripts check structure only; the quality is judged by rubric. Estimated time: 100 minutes.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| The diagnosis lists "culture" without evidence | Opinions standing in for findings | Cite IDs from at least two kinds of evidence per anti-pattern |
| The plan has a dozen actions | A finding became an action for every anti-pattern | Prioritise by effect on the constraint; park the rest with reasons |
| The plan's main action is buying a tool | Falling into the first anti-pattern | Start with the value stream and a target; adopt tools only when they remove the constraint |
| Targets are "improve collaboration" | Unmeasurable | Give a baseline, a number, a date and a source |
| Language names or implies fault in a person | Hero or on-call evidence read as a personal failure | Describe decisions, incentives and structure |
| A confident constraint without data | Assuming the favourite culprit | State what the data does and does not explain; make mapping action one |
| Case study summarised, not analysed | Reporting the source's claims | Fill Evidence and Transferability with what is missing and what must hold |
| Expecting results in a month | Ignoring the J-curve | Set review points and tell sponsors what a dip looks like |

## 10. Best practices

- Name patterns to talk about problems without blaming people.
- Support each finding with at least two kinds of evidence, and say what the evidence cannot show.
- Find the constraint before you choose the action; improve it with a small experiment.
- Keep plans short: a handful of experiments, each with a scope, a target, a stop condition and a review date.
- Prefer removing a step to automating it.
- Read public case studies with the five-part template; treat them as hypotheses.
- Tell sponsors in advance what a temporary dip looks like.
- Keep metrics with teams, and keep individuals out of them.

## 11. Knowledge check

1. **Multiple choice.** A pipeline has an 8-minute build, then waits a median of 84 hours for a manual approval, then 76 hours of manual regression testing. Which anti-pattern is the clearest? (a) Hero culture (b) Automating a broken process (c) Metrics as weapons (d) Cargo-culting
2. **Scenario.** A leadership slide says: "Goal for the year: migrate 90 percent of applications to the new CI/CD platform." Which anti-pattern is this, and how would you rewrite the goal?
3. **Scenario.** A company's deployment scoreboard ranks 14 teams by releases per month. Within a quarter, two teams' release counts triple but customer-reported defects rise. Name the anti-pattern and give two ways the numbers could have been inflated.
4. **Calculation.** In a year, a change board reviews 600 change requests, approves 600 and the median time to approval is 5 days; the pipeline's automated checks take 20 minutes. What is the approval rate, and how many times longer than the automated checks is the median approval time (count calendar time: 1 day = 1,440 minutes)? Name two pieces of evidence you would still need before calling this CAB theatre.
5. **Scenario.** Of 20 incidents in a year, one engineer resolved 12 and another 6. How would you describe this in a blameless review, and what three actions would you propose?
6. **Conceptual.** Give three reasons why a famous company's practice may not transfer to your organisation, and the question from the case template that surfaces each.
7. **Conceptual.** What is the J-curve, and why is "no improvement after two years" a different diagnosis from "no improvement after two months"?
8. **Practical.** Write one small experiment (hypothesis, scope, duration, measure, decision rule) to test whether peer review plus automated checks can replace a weekly board for low-risk changes in one application.

Answers are in `exercises/L11_answers.md`.

## 12. Practical assignment

**Assignment: diagnose Ridgeway Bank (fictional).** Read this evidence from a case organisation and write a one-page diagnosis and a 90-day plan.

- **R1** Leadership mandated migrating all 80 applications to containers "to modernise"; 32 have moved. No target for delivery time was set.
- **R2** Releases happen every 8 weeks, with a change freeze for the 3 weeks before each release.
- **R3** Every change needs sign-off from the architecture board, the security team and the QA lead; median 11 days to sign-off; 99 percent approved.
- **R4** A 12-person "Platform Operations" team performs all production deployments; developers submit tickets; median ticket time 9 days.
- **R5** A monthly report ranks the 14 development teams by number of releases; leaders review it with team managers. Some teams were seen splitting one release into several.
- **R6** Three senior engineers handled 80 percent of the severity-1 incidents last year; there are no runbooks.
- **R7** Postmortems are held after every severity-1 incident, but 70 percent of the follow-up actions are still open after six months.
- **R8** In a survey, 18 percent of developers agree "I can release my change without waiting for another team."
- **R9** Median time from commit to production is 63 days; the automated pipeline run takes 25 minutes.

**Acceptance criteria:** at least four anti-patterns from the catalogue, each citing at least two evidence IDs; a statement of what the evidence explains and does not explain about the 63 days; a plan with three phases, at least three targets with baselines, a review cadence and a "not yet" list; blameless language. Hints in `exercises/L11_hints.md`, solution in `exercises/L11_solution.md`.

## 13. Lesson summary

- Anti-patterns are common, reasonable-looking responses that backfire. Use the catalogue as hypotheses, supported by evidence.
- Eight to look for: tool-first transformation, the DevOps silo, automating a broken process, hero culture, metrics as weapons, CAB theatre, "you build it, you run it" without support, and cargo-culting big tech.
- Start from a value stream and a constraint; if the data does not show the constraint, mapping it is the first action.
- Transformations often show a J-curve: keep changes small and set review points.
- Read public write-ups with the template: context, problem, practice, evidence, transferability; watch for survivorship and missing context.
- A 90-day plan is a handful of small experiments with scopes, numeric targets, a review cadence and a stop condition, and it names what it will not do yet.

## 14. Further learning

All optional.

- **How They SRE** (Unmesh Gundecha and community): an index of first-hand engineering and SRE articles from many organisations, good raw material for case study practice. https://github.com/upgundecha/howtheysre
- **The GitHub Blog: Engineering** (GitHub): first-hand engineering and availability write-ups to read with the template. https://github.blog/engineering/
- **The Phoenix Project** (Gene Kim, Kevin Behr, George Spafford; IT Revolution): a novel that dramatises several anti-patterns, such as heroes and change boards. https://itrevolution.com/product/the-phoenix-project/
