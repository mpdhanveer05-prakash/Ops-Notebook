# Learning Progression

> Phase 3 deliverable · 2026-11-11 · How a learner moves from zero knowledge to job-ready, how courses map to the seven-stage roadmaps, and how to study each lesson.
> Detailed roadmaps per career (Phase 8) will live in `07_Career_Roadmaps/`. This page is the curriculum-level progression they build on.

## 1. The journey

**Zero knowledge → IT fundamentals → technical foundations → DevOps fundamentals → intermediate engineering → advanced engineering → production engineering → job readiness.**

| Stage | Name | Goal | Courses (typical) | Gate to move on |
|---|---|---|---|---|
| 1 | Absolute beginner | Know what computers, operating systems, networks and software delivery are | C01 | C01 skill validations |
| 2 | IT and technical foundations | Administer a Linux server, explain and debug networks, automate with Python and Bash, collaborate with Git | C02, C04, C05, C06, C09 (+ C03/C07 for Infrastructure) | Skill validations of each course; project P01-P03 |
| 3 | Core role-specific technologies | Containers, delivery pipelines, cloud concepts and one cloud | C10, C12, C11, C16, one of C17/C18/C19 (+ C24 for Infrastructure) | P04-P06 |
| 4 | Intermediate engineering | Kubernetes, IaC, observability, configuration management | C15, C13, C25, C14 (path-dependent) | P07-P14 (path-dependent) |
| 5 | Advanced engineering | The path's specialisation | C21 / C22 / C23 / C26 / C20 / C27 / C08 (path-dependent) | Course skill validations at senior level |
| 6 | Real-world production projects | Prove it end to end | Advanced projects P15-P24 (path-dependent) | Project acceptance + portfolio review |
| 7 | Job readiness | Interviews, troubleshooting under time pressure, system design | `08_Interview_Preparation`, job-readiness assessments | Job-readiness gate (`06_Assessments`) |

## 2. Stage mapping by career path

Bold = core; plain = recommended; *(choice)* = one of the first-cloud courses. Optional courses are omitted.

| Stage | DevOps | SRE | Platform | Cloud | DevSecOps | Infrastructure | Cloud DevOps |
|---|---|---|---|---|---|---|---|
| 1 | **C01** | **C01** | **C01** | **C01** | **C01** | **C01** | **C01** |
| 2 | **C02 C04 C05 C06 C09** | **C02 C04 C05 C06 C09**, C08 | **C02 C04 C05 C06 C09**, C08 | **C02 C04 C05 C06 C09**, C03 C07 | **C02 C04 C05 C06 C09** | **C02 C03 C04 C05 C06 C07 C09** | **C02 C04 C05 C06 C09** |
| 3 | **C10 C12 C11 C16** + cloud *(choice)* | **C10 C12 C16** + cloud *(choice)*, C11 | **C10 C12 C11 C16** + cloud *(choice)* | **C12 C16** + cloud *(choice)*, C10 C11 | **C10 C12 C11 C16** + cloud *(choice)* | **C16** C10 C12, **C24** | **C10 C12 C11 C16** + cloud *(choice)* |
| 4 | **C15 C13 C25**, C14 | **C15 C25**, C13 | **C15 C13 C25** | **C13**, C15 C25 | **C15**, C13 C25 | **C14**, C13 C25 | **C15 C13 C25** |
| 5 | C21 C22 C26 | **C22 C26** | **C23**, C21 C22 C26 | C20 C21 C27 | **C21** | (C24 advanced modules) | C20 C21 C22 C27 |
| 6 | P07 P10 P13 P15 P16 | P20 P21 P24 P19 | P18 P16 P15 | P19 P22 P23 | P12 P17 | P01 P14 P09 | P07 P15 P19 P22 |
| 7 | Job-readiness gate | Job-readiness gate | Job-readiness gate | Job-readiness gate | Job-readiness gate | Job-readiness gate | Job-readiness gate |

**C15 for the Cloud path:** Kubernetes is recommended, not core, for Cloud Engineers. They can stop after module C15-M8 (troubleshooting); modules M9-M11 (GitOps, cluster administration, production Kubernetes) form the advanced track for DevOps, SRE, Platform and Cloud DevOps.

Stage 6 project picks are a starting proposal; Phase 8 finalises them with the project specifications.

## 3. Ordering rules

1. A course starts only when its **required** courses (`Course_Dependencies.md`) are complete or tested out.
2. Inside a course, lessons run in ID order; lesson-level prerequisites can point to other courses' lessons.
3. Courses in the same stage can run in parallel when they don't depend on each other (e.g. C05 Python and C04 Networking).
4. Projects start when the courses that prepare for them are done; each project lists its prerequisite courses.
5. Emerging content (C28) comes only after a path's Stage 5.

## 4. How to study a lesson (the routine)

1. **Read with the lab closed.** Sections 1-6. Then explain the idea in two sentences: what problem it solves, and how.
2. **Type, don't paste.** Run the demonstration (§7) yourself, step by step, and compare your output with the expected output.
3. **Change one thing and predict.** Alter a value or a flag, predict the result, run it. If you were wrong, find out why.
4. **Do the lab.** Follow §8 to the validation step. Don't skip cleanup on cloud labs.
5. **Break it.** Use §9 to cause one of the listed failures on purpose and fix it.
6. **Check your knowledge.** Answer §11 without looking back; read the explanations for the ones you missed.
7. **Do the assignment.** §12 on your own. Open the hints only after a real attempt; open the solution last.
8. **Keep evidence.** Commit your lab files and notes to your own Git repository. Your portfolio grows lesson by lesson.

## 5. When you are stuck

1. Re-read the error message slowly; copy the exact text into your notes.
2. Check the lesson's troubleshooting table (§9) for the symptom.
3. Reduce the problem: the smallest command that still fails.
4. Check the basics in order: is it running, is it listening, can I reach it, do I have permission, is the configuration what I think it is.
5. Look at logs (`journalctl`, container logs, `kubectl describe`/`logs`, pipeline logs).
6. Compare with the reference solution only after steps 1-5.
7. Write down the cause and the fix in one line. This becomes an interview story.

## 6. Time expectations

From the syllabus estimates (lessons, labs and assignments; projects add roughly 20-40% on top). Core = required courses plus one first cloud (AWS shown).

| Path | Core courses | Core hours | Recommended courses add |
|---|---|---|---|
| DevOps Engineer | 13 + cloud | ~965 h | ~320 h |
| Site Reliability Engineer | 13 + cloud | ~967 h | ~234 h |
| Platform Engineer | 14 + cloud | ~1,055 h | ~336 h |
| Cloud Engineer | 9 + cloud | ~621 h | ~712 h |
| DevSecOps Engineer | 12 + cloud | ~929 h | ~136 h |
| Infrastructure Engineer | 10 (no cloud required) | ~617 h | ~358 h |
| Cloud DevOps Engineer | 13 + cloud | ~965 h | ~328 h |

At about 10 hours a week, the shared core (~429 h) takes around 10 months and a full DevOps path roughly two years; at 20 hours a week, about half that. These are honest estimates for a beginner, not promises. Prior experience shortens them through test-outs (skill validations), and the first job is realistic well before every recommended course is finished, typically after Stage 6.
