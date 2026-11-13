# Case file: Northgate Home & Garden (fictional)

Northgate Home & Garden is a made-up retailer with 60 shops and a web shop. Its web and mobile platform is built by a "Development" department of 38 engineers and run by an "Infrastructure and Operations" department of 14 engineers. Everything below is invented for this lab. Any resemblance to a real company is accidental.

## A. Interview notes (collected by the consultant in one week)

**Priya, senior developer.** "We finish a feature in about three weeks and then it sits. Releases go out on the first Saturday of each month, and if you miss the cut-off on the 20th you wait another month. Operations owns the servers, and I have never seen the production configuration. When something breaks in production I get a ticket that says 'application error' and nothing else."

**Marcus, operations team lead.** "Developers throw code over the wall and expect us to make it work. Our job is to keep the site up. Every change is a risk, so the Change Advisory Board meets every Tuesday and nothing goes live without its approval and a signed runbook. We have a good record: the site was up 99.9 percent of the time last year, by our calculation."

**Elena, head of Development.** "I report on story points delivered per sprint, and the number has gone up every quarter. I do not know how long a change takes from commit to customer. Nobody has ever asked."

**Tomasz, junior tester.** "I raised in a stand-up that the checkout tests were failing on every release. I was told to put it in the defect tool and that the test environment is 'not a priority'. So I put it in the tool. There are 212 open defects."

**Dana, operations engineer.** "We did try a shared chat channel with the developers last year. The Development director said engineers should not be talking to operations directly, they should raise a ticket. The channel was closed after three weeks."

**Hui, product owner.** "I get a monthly release report with a green or red status. If it is red I get an email asking who is responsible. People now say 'amber' for everything."

## B. Release calendar (last six releases)

| Release | Planned date | Actual date | Changes shipped | Needed hot-fix within a week | Release duration (hours) |
|---|---|---|---|---|---|
| R-2026-02 | 2026-02-07 | 2026-02-07 | 41 | 2 hot-fixes | 9 |
| R-2026-03 | 2026-03-07 | 2026-03-14 | 38 | 1 hot-fix | 11 |
| R-2026-04 | 2026-04-04 | 2026-04-04 | 55 | 4 hot-fixes | 14 |
| R-2026-05 | 2026-05-02 | 2026-05-09 | 47 | 3 hot-fixes | 12 |
| R-2026-06 | 2026-06-06 | 2026-06-06 | 52 | 2 hot-fixes | 13 |
| R-2026-07 | 2026-07-04 | 2026-07-11 | 60 | 5 hot-fixes | 16 |

Release steps are a 31-page document edited by hand by one operations engineer. Builds are made on a developer's laptop and copied to the servers by that engineer. There is one shared test environment, rebuilt manually.

## C. Incident report (excerpt) INC-4471, Saturday 11 July

Summary: during release R-2026-07 the checkout page returned errors for 2 hours 40 minutes.

Cause found: a database setting changed by Development was not in the release document, so it was not applied in production.

Findings of the review board: "The developer did not follow the change procedure and did not update the release document. The operations engineer followed the document as written." Corrective actions: "Remind all developers of the procedure. Add a signature line for the developer to the release document. The developer has been asked to repeat the change-management training."

Not recorded in the report: why a database setting was changed by hand, how long checkout was affected for customers, what would have caught the problem earlier.

## D. Chat excerpts (Development channel, anonymised)

> "Do not mention the failing checkout tests to the CAB, they will block the whole release."

> "I found a faster way to build with a script, but I am not allowed to install anything on the build laptop. Not my department."

> "Can someone tell me where the architecture document is? I think Sam wrote it before leaving. Nobody knows."

> "The monthly retrospective was cancelled again because of the release."

> "Great catch on the cache bug, Aisha. Please log it in the defect tool and assign it to Operations."

## E. Facts and figures the company tracks

- Story points delivered per sprint (Development).
- Server availability per month (Operations).
- Number of open defects (Quality).
- Nobody tracks the time from a commit to production, the share of releases that cause an incident, or the time to restore service.
