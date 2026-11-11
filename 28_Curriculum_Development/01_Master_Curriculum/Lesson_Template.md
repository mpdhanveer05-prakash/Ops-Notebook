# Lesson Template

> Copy this file to `02_Courses/<nn_Course>/lessons/Lxx_<Title_With_Underscores>.md` and fill every section in order.
> Rules: `00_Research_Analysis/Curriculum_Design_Principles.md`. Remove the guidance lines in *italics* when writing.

```yaml
---
id: Cnn-Lxx
course: Cnn
module: Cnn-Mk
title: <Lesson title>
level: foundation | beginner | intermediate | advanced | specialist
type: concept | hands-on | mixed
estimated_minutes: <reading + lab>
prerequisites: [Cnn-Lxx, ...]
environment: browser | local | local-vm | local-containers | local-k8s | cloud-free | cloud-paid
cost: "Free" | "<estimate> if not cleaned up within <time>"
tools: ["<tool> <version>", ...]
diagrams: [Cnn-Dxx]
labs: [Cnn-LABxx]
deprecations: [DEP-nn]
status: draft
last_reviewed: YYYY-MM-DD
validated_on: null   # fill only after every command was executed: {date, os, versions}
---
```

# <Lesson title>

## 1. Lesson introduction
*What are we learning? Why does it matter? Where do real teams use it? Open with the operational problem it solves, in 2-4 short paragraphs.*

## 2. Prerequisites
*What the learner must already be able to do, each item linked to the lesson that teaches it. Include a 3-question self-check.*

## 3. Learning objectives
*After this lesson you will be able to: 4-6 measurable objectives (explain, configure, deploy, diagnose, compare, design...).*

## 4. Conceptual explanation
*First principles, beginner-friendly. Define every term before using it. An analogy is optional and must be followed by the precise technical explanation.*

### Key terms
| Term | What it means | Often confused with |
|---|---|---|

## 5. Architecture and working principles
*How it works inside: components, how they communicate, what happens step by step, common architecture patterns. Reference the diagram(s) by ID and include the Mermaid source or embed.*

```mermaid
%% Cnn-Dxx <title>
```
*Figure caption: what it shows, then the flow in numbered steps. Alt text: one or two sentences.*

## 6. Real-world engineering examples
*2-3 illustrative scenarios ("a payments team with ..."). Do not make unsupported claims about named companies; if citing a public case study, link it in Further learning.*

## 7. Technical demonstration
*Complete, executable example. For each block: what it does, important parameters, expected output, common errors and how to debug them, best practice notes.*

```bash
# command
```
```text
# expected output
```

## 8. Hands-on lab
*Or link to `labs/LABxx_*.md` if long. Required parts:*
- **Objective**
- **Environment and cost** (tier, estimate, free-tier limits)
- **Prerequisites and tools** (with versions)
- **Steps** (command → expected output → why)
- **Validation** (a command or script whose output proves success)
- **Troubleshooting** (symptom → likely cause → fix)
- **Cleanup** (and how to verify nothing is left running or billing)

## 9. Common mistakes and troubleshooting
*Beginner mistakes, production failures, debugging procedure, security mistakes, performance issues.*

## 10. Best practices
*How experienced engineers run this in production, and why.*

## 11. Knowledge check
*At least 6 questions: multiple choice, conceptual, scenario-based and practical. Answers with explanations go in a collapsible block or `exercises/Lxx_answers.md`.*

## 12. Practical assignment
*An independent task: context, requirements, acceptance criteria (testable). Hints and the reference solution go in `exercises/Lxx_hints.md` and `exercises/Lxx_solution.md`, never inline.*

## 13. Lesson summary
*5-8 bullet takeaways.*

## 14. Further learning
*Optional, authoritative references (research keys where possible). They extend the lesson and are never needed to follow it.*
