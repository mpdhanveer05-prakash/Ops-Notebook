# C11-L01 Anatomy of a delivery pipeline: knowledge check answers

1. **b.** Jobs start on separate runners with their own workspaces. Files move between jobs only when the first uploads them as an artifact and the second downloads them. (a is wrong because a workspace is per job; c is wrong because even a self-hosted machine gives each job its own workspace by default; d: the name has no effect.)

2. **c.** A cache is a speed-up. If emptying it changes the *result*, the build depends on hidden state and is not reproducible. (a is the exact mistake to avoid; b confuses cache and artifact; d is wrong because caches are found by a key, usually a hash of the lock file.)

3. A second build is a different build, so the artifact that production runs was never the one that staging tested. Things that can differ for the same commit: the versions of transitive dependencies that were resolved (when no lock file pins them), the base image behind a mutable tag, the build tool version on the runner, embedded timestamps, and environment variables read at build time. Building once and promoting the artifact by digest removes the whole question.

4. The developer waits 40 + 240 + 15 = **295 seconds** for the lint failure. The smallest reordering is to run lint before the integration tests: install (40) then lint (15) is 55 seconds. Better: run lint and unit tests in parallel right after install, and keep integration tests after the build. Parallel candidates: lint and unit tests (and a type check, if there were one); the build can also start after install.

5. B finishes at 10 + 20 = 30, C at 10 + 30 = 40, D needs both so it starts at 40 and finishes at 55. The wall-clock time is **55 s** and the critical path is **A, C, D**. The sum of durations is 10 + 20 + 30 + 15 = **75 s**; parallelism saves 20 s because B runs beside C.

6. Arguments for keeping Jenkins: it is self-managed, so code stays inside the network, which meets the security rule; the team already has the skills and 150 working jobs, so migration cost and risk are large; pipelines can be improved in place (move jobs into Jenkinsfiles, share common steps in a library, move to ephemeral agents). A condition under which migrating still makes sense: the organisation is consolidating on a self-managed platform that offers CI (for example self-managed GitLab) and the maintenance cost of Jenkins plugins and controller upgrades exceeds the migration cost, or the Jenkins team is shrinking.

7. The recipe lines are indented with spaces instead of a tab. `cat -A Makefile` shows tabs as `^I`; a recipe line without `^I` at the start is the culprit. (`grep -nP '^ +\S' Makefile` also finds space-indented lines.)

8. An **ephemeral** runner exists for one job and is destroyed (a fresh container or VM): benefit, every job starts clean so nothing leaks between jobs; cost, slower start and no local caches. A **persistent** runner stays alive between jobs: benefit, fast start and warm caches; risk, leftovers (files, caches, secrets) from one job can affect or be read by a later job, and it needs patching and cleanup.

9. Docker Hub Automated Builds is **deprecated**, with access promised until 1 April 2027 (checked 2026-11-17). Reasons to build in your own pipeline anyway: the image is built from the same commit that passed your tests, in the same pipeline that scans it and records its digest; you control the build environment, caching and multi-platform options; and the pipeline can push the same image to whichever registry you actually deploy from.
