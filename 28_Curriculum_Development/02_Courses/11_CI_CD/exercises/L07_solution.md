# C11-L07 The build that only fails in CI: reference solution

The three injected faults and their fixes are reproduced by `solution.sh` in `labs/LAB07_The_Build_That_Only_Fails_In_CI/`.

## Fault 1: expired Nexus CI token

**Symptom:** `npm ci` exits with `401 Unauthorized` against `http://localhost:8081/repository/npm-group/`.

**Diagnosis:** Scope is all npm jobs. Scope rules out a code change. `curl -u ci-user:$NPM_TOKEN http://localhost:8081/service/rest/v1/repositories` returns 401, confirming the token is wrong. In Nexus Security > Users > ci-user, the token shown differs from `$NPM_TOKEN`.

**Fix:** Regenerate the Nexus CI token (Security > Users > ci-user > Reset API key) and update the environment variable: `export NPM_TOKEN=<new-token>`.

**Prevention:** Add a Nexus token expiry date to the team rotation checklist. After every rotation, run a one-step CI dry-run (`npm ci --dry-run`) with the new token before the old one expires.

## Fault 2: wrong group member order

**Symptom:** `npm install @brewbase/logger` returns `ETARGET: No matching version found` even though the package is published in Nexus.

**Diagnosis:** The npm group has `npm-proxy` before `npm-hosted`. The proxy checks `registry.npmjs.org` for `@brewbase/logger`, gets a 404, and the group returns that 404 without checking the hosted repo.

**Fix:** In Nexus, edit the npm group repository and move `npm-hosted` above `npm-proxy` in the member list.

**Prevention:** Add a comment to the Nexus setup script documenting the required order. Add an automated smoke test after any Nexus group reconfiguration: `npm install @brewbase/logger --dry-run` from inside a container that uses the group.

## Fault 3: full blob store

**Symptom:** `docker push` hangs or returns `503 Service Unavailable`.

**Diagnosis:** `docker exec nexus df -h /nexus-data` shows 97% usage. Nexus returns 503 on write operations when the blob store is full.

**Fix:** Remove unused components (System > Tasks > "Delete unused components", or browse and delete old snapshots). Alternatively, prune Docker images older than 30 days via a scheduled cleanup task.

**Prevention:** Add a Prometheus alert at 80% blob store usage. Set a Docker cleanup policy to delete images older than 90 days and untagged images older than 7 days.

## Marking the incident notes

A strong note per fault: symptom (exact error), scope (which jobs/runners), recent change (what triggered it), reproduce (how), root cause (one sentence), fix (command or UI action taken), prevention (specific, assigned action with a due date or trigger).
