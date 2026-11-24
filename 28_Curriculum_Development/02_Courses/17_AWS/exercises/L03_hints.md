# C17-L03 — Roles for workloads, cross-account access and federation: Knowledge Check Hints

**Q1 hint:** Think about which HTTP methods are blocked by CSRF protections in browsers and proxy servers, and what that means for SSRF attacks that rely on redirected GET requests.

**Q2 hint:** Count the network hops from the container process to the IMDS endpoint. The PUT request to get the IMDSv2 token has a TTL measured in network hops, not time.

**Q3 hint:** Imagine a third-party service that knows a role ARN in your account and can call AssumeRole on your behalf. The External ID is a secret that only the legitimate caller knows.

**Q4 hint:** `AssumeRole` requires the caller to already be an AWS principal. What if the caller is a CI system with no AWS identity at all?

**Q5 hint:** Instance profiles propagate quickly but not instantly. Also think about where the application code looks for credentials when the IMDS call fails silently.

**Q6 hint:** "Expired token" means the credentials being used to call AssumeRole have themselves expired. What type of credential expires on its own?

**Q7 hint:** The credential provider chain is checked in order. What is the first item in the chain?

**Q8 hint:** Think about what `repo:myorg/*` matches — every repository in the organisation, including ones you do not control.
