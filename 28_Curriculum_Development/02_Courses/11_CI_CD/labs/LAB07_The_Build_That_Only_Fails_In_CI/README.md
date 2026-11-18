# C11-LAB07: The build that only fails in CI

**Tier:** local-containers. **Cost:** Free. **Time:** 60 to 90 minutes. **Automation:** manual (broken-start lab).

## Objective

Start from a broken C11-LAB06 environment (injected by a setup script). The orders-api pipeline fails with three sequential errors: `E401 Unauthorized`, then `ETARGET: No matching version found` for a package that exists, and then the Docker push hangs indefinitely. Apply the five-step diagnostic method: read the first error, narrow the scope, form a hypothesis, reproduce locally, fix and prevent. Success: the pipeline is green twice in a row from a clean cache, and you have written an incident note covering symptom, cause, fix and prevention for each of the three faults.

## Environment and cost

- The C11-LAB06 Nexus CE environment (must be running before you run the setup script).
- The `lab-setup.sh` script injects three faults into the live Nexus state.
- Ubuntu 24.04 host with Docker Engine.

## Prerequisites

C11-L07 (the lesson) and C11-LAB06 (the Nexus CE environment must be working before the faults are injected).

## The three injected faults

| # | Symptom | Do not look at the hints yet |
|---|---|---|
| 1 | `npm install` returns `E401 Unauthorized` | The pipeline authenticates to Nexus but is rejected |
| 2 | `npm install @brewbase/logger` returns `ETARGET: No matching version found` | The package exists and was listed in the Browse view yesterday |
| 3 | `docker push` starts but never completes | No progress, no error, no timeout |

## Steps

1. **Confirm C11-LAB06 is healthy**: all three builds (npm, pip, dotnet) must pass before you run the setup script.
2. **Run the setup script** to inject the faults: `bash lab-setup.sh`.
3. **Run the pipeline** (or simulate it locally with the same commands). Note the first error only — do not scroll to the bottom.
4. **Apply the five-step method** to each fault:
   - Read the first error
   - Narrow the scope: is it one job, one runner, all pipelines?
   - Form a hypothesis
   - Reproduce locally with the same container image the CI runner uses
   - Fix and prevent
5. **Write an incident note** (`incident-note.md`) with four fields per fault: symptom, root cause, fix applied, prevention added.
6. **Re-run the pipeline** from a clean cache twice in a row. Both runs must be green.

## Hints (do not read until you have tried each fault)

- **Fault 1**: Nexus user tokens have an expiry. Check the token's expiry date in the Nexus UI (Security > Users > ci-publisher > Tokens).
- **Fault 2**: The npm group repository's member order was changed. The proxy is now listed before the hosted repository. The package exists only in the hosted repository, so the proxy checks npmjs.org first and returns "not found" before it reaches the hosted member. Fix: move npm-hosted to the top of the group member list.
- **Fault 3**: The blob store that backs the Docker hosted repository has reached its configured soft quota. Nexus blocks new writes but does not error — the push just stalls. Fix: increase or remove the blob store soft quota in the Nexus UI (Repository > Blob Stores > default > Edit).

## Success criteria

- The pipeline is green twice in a row from a clean cache (`docker builder prune` + `npm cache clean --force` between runs).
- `incident-note.md` has three entries, each with symptom, root cause, fix and prevention.
- Each prevention measure would catch the fault before it reaches CI (token rotation reminder, linting the group member order in a startup check, blob store alerting).
