# C01-L16 Knowledge check: answers

1. **c) Staging.** Staging is the rehearsal environment: built to be as close to production as the team can afford, with realistic (masked) data, so that final checks, user acceptance testing and the deployment procedure itself can be practised before customers are involved. Development is one developer's working area and test is a shared place for automated and manual tests on made-up data; neither tries hard to look like production. A developer's laptop (d) is a development environment.

2. **a) Unit.** The test exercises one function on its own, with no database, network or other component involved. An integration test (b) would involve the function plus something real it depends on, such as a test database. An end-to-end test (c) would drive the whole user journey through the web page. User acceptance (d) is a person confirming the feature meets their need, not a check on one function's return value. (The value 9 comes from (5 + 1) × 3 ÷ 2 = 9.)

3. **b) A limit on work in progress.** Kanban's core practices are visible work on a board, a WIP limit per column, and measuring and improving flow. Fixed sprints (a) belong to Scrum; formal phase sign-off (c) and gathering all requirements first (d) belong to waterfall.

4. **Deploying** puts a version of the software onto an environment's servers so it is running there. **Releasing** makes the version or feature available to users, and includes the decision that it is ready. A team may deploy without releasing by shipping the code with a **feature flag** switched off. Good reasons include:
   - keeping deployments small and routine, so that the risky moment (users seeing the feature) becomes a switch that can be turned off again instantly, with no redeploy;
   - turning the feature on for one pilot shop first, as in the wait-time trace, to learn before everyone sees it;
   - coordinating with something outside engineering, such as a marketing launch date.

   Any one well-explained reason earns the mark.

5. **Example answer.**
   > As a **customer browsing on my phone**, I want **the menu page to appear quickly even on a slow mobile connection**, so that **I can order before I reach the front of the queue**.
   >
   > 1. **Given** a phone on a simulated 4G connection and the full menu of 60 items, **when** I open the menu page, **then** the items and prices are visible within 2 seconds in at least 95 out of 100 attempts.
   > 2. **Given** the menu data has not changed since my last visit, **when** I open the page again, **then** the page downloads no more than 200 KB.

   **What makes it correct:** "faster" has been replaced by numbers someone else can measure with a yes/no (a time limit, a network condition, a pass rate, a size). The story names a user, a need and a benefit. Your numbers can differ; what matters is that they are specific, include the conditions of the measurement, and that both criteria describe a result a user or tester can observe, not a task such as "add caching". This is a non-functional requirement (speed), which is why the criteria are about measurements rather than features.

6. **A waterfall (plan-driven) approach, with stage gates.** The requirements are fixed by contract, changes are expensive and risky (patient safety), and the regulator needs documented evidence that each phase (requirements, design, build, verification) was completed and reviewed. A sequential model with formal sign-off between phases produces exactly that evidence. The team may still work in short internal iterations during build, but the overall project is plan-driven.

   **Main risk:** problems in the requirements or design are found late, during the final testing phases, when they are expensive and slow to fix; users (clinicians) see the working system only near the end. Mitigations include early prototypes reviewed by clinicians and thorough requirement reviews, but those are extras, not the core of the model.

7. **Three likely kinds of drift and how to check each** (any three well-explained answers earn the marks):

   | Kind of drift | Why it would cause database timeouts | How to check |
   |---|---|---|
   | **Data volume** | Production has millions of orders; staging has a few hundred. A query that is instant on small data becomes slow on large data | Compare row counts of the main tables in both environments; run the slow query against a realistic-sized copy |
   | **Database schema or index differences** | An index was added by hand in staging (or is missing in production), so the same query is fast in one and slow in the other | Compare the list of indexes and the schema version (migration number) in both databases |
   | **Configuration** | The connection-pool size, timeouts or memory settings differ between environments | Compare the `orders-api` and PostgreSQL configuration files or settings side by side; ideally both come from version control |
   | **Versions** | PostgreSQL, the database driver or OS patches differ | List the installed versions in both environments and compare |
   | **Scale and load** | Production has many servers and real traffic competing for connections; staging has one server and no load | Compare the number of `orders-api` instances and the connection count on the database during the failure |
   | **Manual changes** | Someone edited a setting directly on a production server | Check the change log and tickets; compare the server's current settings with what version control says they should be |

8. **Handoffs in the section 5.1 trace:**
   1. Shop manager → product owner (the request).
   2. Product owner → developers, designer and operations engineer (story to design).
   3. Designer → front-end developer (the sketch to build).
   4. Developer → reviewer (pull request) and back.
   5. Developers → tester (build to test), and tester → developers (the "0 minutes" defect sent back).
   6. Tester → shop manager (UAT in staging).
   7. Team → release/change approver (approval).
   8. Release → operations engineer and pipeline (deploy).
   9. Operations → pilot shop staff (briefing), and shop → support desk → operations (the "unavailable" question).
   10. Shop staff and monitoring → product owner (feedback into the backlog).

   **Which two to shorten first (example answer; other well-argued choices are acceptable):**
   - **Build → test → build loop.** Run the end-to-end check automatically in the CI pipeline and have the developer and tester agree test cases from the acceptance criteria before coding. The "0 minutes" defect would then be caught on the pull request, minutes after it was written, instead of after a handoff to a tester.
   - **Release → deploy (approval plus handing to operations).** Make the change type standard or approve it from automated evidence (tests passed, review done), and have the developers who built the feature take part in deploying and watching it, using the pipeline and the feature flag. This removes a queue for a meeting and keeps the people with the context involved when it goes live.

   A good answer names the cost of each chosen handoff (waiting, lost context, or diluted responsibility) and a concrete change (automation, shared responsibility, or a pre-approved change type), not just "communicate better".
