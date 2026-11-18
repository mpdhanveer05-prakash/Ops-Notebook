# C11-L06 Exercise hints

## Exercise 1 — Why artifact repositories exist

**Hint 1:** Think about what happens when `registry.npmjs.org` is unreachable at 2 AM during a nightly build. Would a rebuild help?

**Hint 2:** The Docker Hub unauthenticated pull limit is 100 pulls per 6 hours per IP. How many parallel CI jobs does it take to hit that in one pipeline run?

**Hint 3:** Look up the "left-pad incident" (2016). What happened, and how would a proxy repository have prevented it?

## Exercise 2 — Repository types

**Hint 1:** You need one URL in `.npmrc` that serves both internal packages you publish and public packages from npmjs.org. Which repository type gives you one URL that aggregates both sources?

**Hint 2:** When Nexus checks a group repository, which member is checked first — hosted or proxy? Why does the order matter?

**Hint 3:** You publish `@brewbase/shared@1.0.0` to the hosted repository. A developer runs `npm install @brewbase/shared`. Which URL do they point `.npmrc` at?

## Exercise 3 — Tokens and access control

**Hint 1:** A CI pipeline authenticates to Nexus to push Docker images. Should you use the pipeline's personal credentials or a user token? Why?

**Hint 2:** What is the minimum set of Nexus privileges required for a CI pipeline that only reads npm packages (never publishes)?

**Hint 3:** Nexus anonymous access is off. A `docker pull` from the Docker group repository returns 401. The pipeline has no `docker login` step. What is the fix?

## Exercise 4 — Nexus CE vs alternatives

**Hint 1:** Your team uses GitHub already. What is the simplest way to host Docker images and npm packages without running additional infrastructure?

**Hint 2:** An enterprise client requires S3 as the blob store backend. Can you use Nexus CE? What is the alternative?

**Hint 3:** Harbor is often compared to Nexus for Docker images. What does Harbor offer that Nexus CE does not for container-specific use cases?
