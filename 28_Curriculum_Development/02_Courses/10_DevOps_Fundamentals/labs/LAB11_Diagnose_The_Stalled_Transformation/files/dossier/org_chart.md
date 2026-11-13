# Northgate Mutual Insurance: technology organisation (fictional)

Reference IDs: O1 to O8.

- **O1** Head of Technology (reports to the COO). Annual objective for 2025 and 2026: "implement the new CI/CD platform".
- **O2** Development: 11 product teams (6 to 9 people each), organised by system layer: web front end, policy back end, claims back end, data. A customer-facing change such as "add a claims-status page" needs work from three or four of these teams.
- **O3** Quality Assurance: one central team of 14 testers. Manual regression test is scheduled per release by this team.
- **O4** Operations: 22 people in two shifts. They own production access; developers have none.
- **O5** DevOps Team (new, 2024): 9 people. Owns the CI/CD platform, writes pipelines for application teams on request, and is the only group allowed to change them. Median queue for a pipeline request is 4 weeks (from the team's own board).
- **O6** Change Advisory Board (CAB): chaired by the Head of Operations; meets Thursdays; members from Operations, QA, Security, two directors.
- **O7** On-call: since 2025 developers are on call for their services "because you build it, you run it". There is no on-call training, no shared runbook template, and no reduced workload for people on call.
- **O8** Executive scorecard: lists deployments to production per team per month, ranked, and is reviewed in the monthly leadership meeting.
