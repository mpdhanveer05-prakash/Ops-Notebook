# C11-L07 Diagnosing broken builds and artifact flows: knowledge check answers

1. The first question is: **is the problem in the CI connection to Nexus or in Nexus itself?** Because `.npmrc` points at Nexus (not `registry.npmjs.org`), `ENOTFOUND registry.npmjs.org` means npm fell back to the public registry — which means Nexus returned a 404 or was unreachable, forcing a fallback, or the proxy repository's upstream URL is misconfigured. Check whether Nexus is running (`curl http://nexus:8081/service/rest/v1/status`) before reading any code.

2. Scope tells you that the failure is **runner-specific**, not a code problem. `linux-02` has a different environment from `linux-01`. Check on `linux-02`: disk space (`df -h`), Docker daemon status (`systemctl status docker`), network reachability to Nexus (`curl -v http://nexus:8081`), and whether the runner's cache is poisoned. Do not look at the pipeline definition until you have ruled out the hardware.

3. The right response is to **apply the six-step method before re-running again.** One re-run is acceptable to rule out a one-time transient fault. Three failures in a week means it is not transient. Find the first error, determine scope (is it always the same step?), look for the recent change, and reproduce it locally. Re-running masks a real fault and delays the fix.

4. Steps to reproduce locally:
   - Pull the exact image: `docker pull node:22-alpine`
   - Start a container with the same working directory, environment variables and network settings the CI step uses: `docker run --rm -it -e NPM_CONFIG_REGISTRY=http://nexus:8081/repository/npm-group/ --network host -v "$(pwd)":/workspace -w /workspace node:22-alpine sh`
   - Inside the container, run exactly the failing step: `npm ci`
   - If it fails here, the problem is in the command or configuration. If it succeeds, the fault is in the runner's environment (network routing, secrets injection, DNS).

5. The most likely cause is that the CI user has the `nx-repository-view-docker-*-read` privilege but not `nx-repository-view-docker-*-add` (or `nx-component-upload`). The minimal fix: add the `nx-repository-view-docker-hosted-add` privilege (or the built-in `nx-repository-view-FORMAT-REPO-*` role that includes add) to the CI user's role. Do not add `nx-admin`.

6. The token was rotated in Nexus but the **GitHub Actions secret was not updated with the new value**. The pipeline ran Friday before the grace period ended on the old token. By Monday the old token was invalid. Prevention: add token expiry to the rotation checklist, and after every Nexus token rotation, immediately update the corresponding CI secret and run a no-op pipeline to verify.

7. Lock-file drift occurs when `package.json` and `package-lock.json` are out of sync — typically when a developer runs `npm install new-package` without committing the updated lockfile. CI runs `npm ci`, which enforces the lockfile strictly and fails if the lockfile does not match `package.json`. Locally it passes because `node_modules` already contains the package from the previous `npm install`. The fix: always commit lockfile changes with `package.json` changes, and use `npm ci` (not `npm install`) in CI.

8. **Incident note template:** "On [date], [service] CI failed with [error] in [step]. The root cause was [cause]. The fix was [action taken]. To prevent recurrence: [specific prevention action — alert, test, documentation update, rotation checklist change]."
