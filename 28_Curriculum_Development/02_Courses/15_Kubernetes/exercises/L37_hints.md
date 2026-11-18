# C15-L37 assignment hints

Open one hint at a time, after a real attempt.

<details>
<summary>Hint 1: using readiness-check.sh effectively</summary>

Run `bash readiness-check.sh` before touching anything to establish a baseline — it will list all failing checks. Each check outputs a one-line result: `PASS` or `FAIL: <description>`. Read the description carefully before searching for the fix: it usually names the resource and the problem. Work through the failing checks from the top (foundation checks first: cluster health, then namespace security, then workload checks, then observability).
</details>

<details>
<summary>Hint 2: diagnosing PDB and probe issues</summary>

For PDB issues: `kubectl get pdb -n brewbase` shows all PodDisruptionBudgets. If a Deployment is missing one, create it with `kubectl create pdb <name> --selector=app.kubernetes.io/name=<component> --min-available=1 -n brewbase`. For probe issues: `kubectl get deploy -n brewbase -o yaml | grep -A10 readinessProbe` to see which Deployments are missing probes. Add them to the pod template's container spec.
</details>

<details>
<summary>Hint 3: recording findings in the required format</summary>

For each of the ten seeded defects, record:
1. **Area:** one of: availability, security, observability, cost, upgrades, recovery.
2. **Severity:** Critical, High, Medium, or Low.
3. **Evidence:** the exact command you ran and its output (copy-paste, not paraphrase).
4. **Fix applied:** the manifest change, kubectl command, or Helm values change.
5. **Verification:** the command that confirms the fix and its output.
Create a file `readiness-report.md` with one section per finding using this structure.
</details>

<details>
<summary>Hint 4: OpenCost / mock data cost section</summary>

If OpenCost is running: `kubectl port-forward -n opencost svc/opencost 9090:9090` then `curl http://localhost:9090/model/allocation?window=7d&aggregate=deployment`. Each Deployment shows `cpuEfficiency` and `memoryEfficiency`. Flag any Deployment below 20% efficiency. If the lab provides mock data, read it from `/lab/files/cost-data.json` and calculate efficiency as `actualUsage / request`. Rank right-sizing opportunities by monthly savings (efficiency gap × request size × hourly cost).
</details>
