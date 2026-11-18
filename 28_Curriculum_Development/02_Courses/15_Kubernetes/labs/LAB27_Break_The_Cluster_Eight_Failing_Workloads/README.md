# C15-LAB27 Break the cluster: eight failing workloads

> Lesson: C15-L27 A systematic method for failing workloads · Tier: `local-k8s` · Cost: free · About 120 to 150 minutes · Status: draft · **Broken start**

## Objective

Eight independent workloads in namespace `lab27` are broken, one per failure class. Diagnose each from its symptoms with the workflow (scope, status, describe, events, logs, exec or debug, compare), fix it with one change, verify, and write a one-paragraph incident note for each.

## Environment and cost

Ubuntu 24.04 with Docker Engine and internet access. About 1.5 GB RAM for a single-node kind cluster. Public image only (`docker.io/library/busybox:1.36`). No accounts, secrets or paid services; the Secret in S3 holds a made-up value.

## Prerequisites

C15-L27 read (sections 4 and 7), C15-L26, C15-L23.

## Tools and versions

kind v0.33.0, node image `kindest/node:v1.37.0` (digest in `files/lib.sh`), kubectl v1.37.0, Bash. **Status:** manifests parsed offline, scripts syntax-checked; **not run** against Docker or in CI.

## What you will build

```text
namespace lab27: s1, s2, s3, s4, s5, s7, s8 (Deployments), s6 (a Pod), Service s8, Secret s3-secret
~/c15-lab27/incident.md  YOUR notes: headings ## S1 ... ## S8
```

The scenario names give nothing away. Time yourself: aim for about 10 to 15 minutes per scenario. The graded hints in `exercises/L27_hints.md` cost points when used: self-score 10 points per scenario, minus 2 for hint level 1, 4 for level 2, 6 for level 3.

## Steps

1. **Break it.** `bash setup.sh`. Expected: kind cluster, eight workloads, and `Setup complete.`
2. **Scope.** `kubectl -n lab27 get pods,deploy,svc,endpointslices` and write down the status of each of the eight.
3. **For each scenario**: `describe`, events, logs (`--previous` where needed), the precise fact (for example `jsonpath` of `lastState`), then one fix. Verify with the same evidence. Do not delete Pods to "reset" them.
4. **Write the note** for each scenario in `~/c15-lab27/incident.md` under its heading: symptom, evidence, cause, fix, prevention.
5. **Check.** `bash check.sh`. It fails right after setup. `bash solution.sh` applies the reference fixes and writes reference notes (overwriting yours, so use it last).

## Validation

`check.sh` requires: the seven Deployments fully available; Pod `s6` gone; Service `s8` with endpoints; no recent OOM kill on `s4`; and a note under each heading `## S1` to `## S8` of at least 15 words that contains a keyword naming the cause (for example `finalizer` for S6, `selector` or `endpoint` for S8). It prints `PASS`/`FAIL` and exits non-zero on failure.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Fix applied, Pod unchanged | You edited a Pod, not its Deployment | Patch the Deployment |
| `check.sh` fails S4 after raising the limit | The old Pod's `lastState` is still visible | Wait for the rollout to replace the Pod |
| Note check fails | Placeholder text or missing keyword | Rewrite under the correct heading with the cause named |
| S6 will not go away | Finalizer still present | Look at `metadata.finalizers`, then decide how to remove it |
| `kubectl logs` empty for S2, S3, S5, S7 | Container never started | Read `describe` and events |

## Cleanup

`bash cleanup.sh` deletes the cluster and `~/c15-lab27`.

## Stretch goals

- Use `kubectl debug` with a `--copy-to` copy of S1 to inspect its environment with a shell.
- Create a private-registry failure: push nothing, but point S2 at a name that needs credentials, create a `docker-registry` Secret with fake values and observe the changed event message.
- Write the personal five-command checklist per status from the assignment.
