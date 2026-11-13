# C16-L27 Choosing a provider and the Brewbase capstone design: reference solution

The script was run on 2026-11-13 on the author's machine (Windows, Git Bash, CPython 3.13). **The scores are illustrative judgements made for the exercise, not measurements**; other defensible scores exist, and a learner's own evidence may differ. The only data point taken from the research is the job-market sample in section 4.4 (AWS 58 percent, Azure 41 percent and Google Cloud 31 percent of the Indian postings). Region lists, discount names, services and prices must be checked in the providers' current documentation; the solution does not state any price or limit.

## Part 1: weighted matrix (`choose.py`)

Criteria in order: services, regions, licences and skills, pricing model, ecosystem, job demand.

```python
CRITERIA = ["services", "regions", "licences_skills", "pricing_model", "ecosystem", "job_demand"]
PEOPLE = {
    "Asha":  {"weights": [3, 2, 1, 2, 4, 5],
              "AWS": [5, 4, 3, 3, 5, 5], "Azure": [5, 5, 3, 3, 4, 4], "GCP": [4, 4, 3, 3, 4, 3]},
    "Ravi":  {"weights": [3, 2, 5, 3, 2, 3],
              "AWS": [5, 4, 2, 3, 5, 5], "Azure": [5, 5, 5, 3, 4, 4], "GCP": [4, 4, 2, 3, 4, 3]},
    "Meera": {"weights": [3, 2, 5, 2, 4, 1],
              "AWS": [5, 4, 3, 3, 5, 5], "Azure": [5, 5, 3, 3, 4, 4], "GCP": [4, 4, 5, 3, 5, 3]},
}
for name, p in PEOPLE.items():
    totals = {k: sum(w * s for w, s in zip(p["weights"], p[k])) for k in ("AWS", "Azure", "GCP")}
    best = max(totals, key=totals.get)
    print(f"{name:6} weights {p['weights']}  totals {totals}  -> {best}")
```

```text
Asha   weights [3, 2, 1, 2, 4, 5]  totals {'AWS': 77, 'Azure': 70, 'GCP': 60}  -> AWS
Ravi   weights [3, 2, 5, 3, 2, 3]  totals {'AWS': 67, 'Azure': 79, 'GCP': 56}  -> Azure
Meera  weights [3, 2, 5, 2, 4, 1]  totals {'AWS': 69, 'Azure': 66, 'GCP': 74}  -> GCP
```

Evidence notes (one line each, illustrative):

- **Job demand:** AWS 5, Azure 4, Google Cloud 3, from the Indian shares of the course sample (58, 41, 31 percent; n = 105, a snapshot).
- **Licences and skills:** Ravi's employer runs Windows Server, SQL Server and Microsoft 365: Azure 5, others 2. Meera's team and data products are on Google: Google Cloud 5, others 3. Asha has no constraint: 3 for all.
- **Services and regions:** all three are capable and have regions in India at the time of writing (check the current regions list); small differences scored 4 to 5.
- **Pricing model:** 3 for all; the model differs in kind (commitment discounts, spot capacity) and the total depends on the workload, so no provider is scored higher without an estimate (C16-L24).
- **Ecosystem:** AWS has the broadest community; Google Cloud is strong for Kubernetes and data (scored 5 for Meera's Kubernetes focus).

Note the result: three people, three different answers, each from their own weights; no tie in any of the three.

## Part 2: decision record for Ravi

- **Context:** Ravi is joining the IT team of a manufacturing company that runs Windows Server, SQL Server and Microsoft 365, and that already holds Microsoft licences. He wants to be useful in the first months.
- **Decision:** Learn Azure first, with Microsoft Entra ID and Windows workloads as the focus; learn AWS second.
- **Consequences:** Good: his skills match the employer's identity, licensing and tools; documentation and colleagues are in the same vocabulary. Bad: a smaller share of the job postings in the course sample name Azure than AWS (41 against 58 percent in the Indian sample); if he moves to an AWS shop, he must remap names (the concepts transfer).
- **Rejected alternatives:** AWS first (larger market share, but no immediate use at this employer); Google Cloud first (no existing Google footprint at the employer).
- **What would change my mind:** the employer announcing a migration of its identity or workloads to another provider; or a decision by Ravi to move to a company with a different cloud; or a change in the employer's licensing so that the Microsoft advantage vanishes.

## Part 3: five mapping rows (a sample; the page and date must be the learner's own)

| Row | AWS / Azure / Google Cloud | A difference to check in current documentation |
|---|---|---|
| Virtual network | VPC / Virtual Network / VPC network | How subnets relate to zones (zone-bound in AWS; spanning zones in Azure; regional in Google Cloud, with a global network) |
| Object storage | S3 / Blob Storage / Cloud Storage | Options for immutability and retention (object lock; immutable blob policies; retention policies and bucket lock) |
| Managed PostgreSQL | RDS for PostgreSQL / Azure Database for PostgreSQL / Cloud SQL for PostgreSQL | High-availability options and failover behaviour |
| Identity | IAM / Entra ID with RBAC / Cloud IAM | Where the directory sits; how permissions are inherited |
| Container registry | ECR / Container Registry / Artifact Registry | Google Container Registry writes were shut down in 2025 (DEP-12); Artifact Registry replaces it |

The author did **not** read the providers' current pages for this exercise: the "difference to check" column is a list of what to look up, not a verified statement. A learner's answer must state the page and the date they read it, or "not checked".

## Part 4: facts that may have changed

Region lists (new regions open), discount programme names and terms, free-tier terms, service names (renames and retirements), the shares in the job-market sample, and whether the employer's licences give a price advantage.

## Marking notes

| Criterion | Full marks |
|---|---|
| Script | Runs; weights and scores visible; totals in the document equal the output |
| Different results | Three different weight sets, reasons from the person's situation, at least one non-AWS winner with justification |
| Decision record | Five parts; "what would change my mind" is a testable condition |
| Mapping | Five rows each with a source and date or an honest "not checked" |
| Honesty | At least one stale-fact risk; no price or limit stated without a source and date |

Common faults: scoring first and choosing weights to match; the same weights for every person; treating a score as a measurement; stating a region count or a price from memory.
