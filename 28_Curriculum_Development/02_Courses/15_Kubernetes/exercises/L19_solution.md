# C15-L19 assignment: reference solution and marking notes

## Experiment 1: unknown key with no schema

**Setup:** Add `database.hots: db-service` to `values.yaml`. Run `helm upgrade brewbase-dev oci://localhost:5001/charts/brewbase --version 0.1.0 -n brewbase-dev --plain-http`.

**Expected result:** Helm exits 0. Release status is `deployed`. Application cannot connect to the database (it reads `database.host`, which was unchanged). `helm history brewbase-dev -n brewbase-dev` shows the new revision as `deployed`.

**Fix:** Add `values.schema.json` with `additionalProperties: false`. Now re-run with the same bad values file: Helm exits non-zero with:
```
Error: values don't meet the specifications of the schema(s) in the following chart(s):
brewbase:
- database: Additional property hots is not allowed
```

## Experiment 2: schema rejects the bad values file

**Setup:** `values.schema.json` as described in Hint 2 is present in the chart. The bad values file still has `database.hots`.

**Expected result:** `helm upgrade` exits 1 immediately, before contacting the cluster. The error message names the offending key. `helm history` shows no new revision (validation happens before the release is recorded).

**Fix:** Correct the typo in the values file to `database.host: db-service`. Re-run: Helm exits 0, release is `deployed`.

## Experiment 3: failing pre-upgrade hook Job

**Setup:** `templates/hooks/fail-hook.yaml` with `"helm.sh/hook": pre-upgrade` and command `exit 1`. Run `helm upgrade`.

**Expected result:** The Job is created, runs, fails. Helm waits for the Job to succeed; it does not. After the hook timeout, the release is marked `failed`. `helm history` shows the new revision as `failed`. The Job object remains in the namespace.

**Inspect the failure:**
```bash
kubectl get jobs -n brewbase-dev -l helm.sh/hook=pre-upgrade
kubectl logs -n brewbase-dev job/<job-name>
# (empty output; exit code was 1)
```

**Fix:** Change the Job command to `sh -c "echo migration complete; exit 0"`. Roll back the failed release: `helm rollback brewbase-dev -n brewbase-dev`. Re-upgrade: the hook Job exits 0, the release proceeds to `deployed`.

## helm history output (expected)

```
REVISION  UPDATED                   STATUS     CHART              APP VERSION  DESCRIPTION
1         2026-11-18 10:00:00       superseded brewbase-0.1.0     1.0.0        Install complete
2         2026-11-18 10:05:00       deployed   brewbase-0.1.0     1.0.0        Upgrade complete
3         2026-11-18 10:10:00       failed     brewbase-0.1.0     1.0.0        Upgrade "brewbase-dev" failed: pre-upgrade hook failed
4         2026-11-18 10:15:00       deployed   brewbase-0.1.0     1.0.0        Rollback to 2
5         2026-11-18 10:20:00       deployed   brewbase-0.1.0     1.0.0        Upgrade complete
```

## Marking table (10 points)

| Criterion | Evidence | Points |
|---|---|---|
| Experiment 1 documented with error message and fix | Written documentation | 2 |
| Experiment 2 documented: schema rejects the bad key fast | Schema file shown; `helm lint` output | 2 |
| Experiment 3 documented: Job logs inspected; rollback performed; fix deployed | `kubectl logs` output; `helm history` table | 3 |
| `helm history` output included for each experiment | Full table with statuses | 2 |
| Each root cause named precisely | Documentation names the exact mechanism | 1 |
