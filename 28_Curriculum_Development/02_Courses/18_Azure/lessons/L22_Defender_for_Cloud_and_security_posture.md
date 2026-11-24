---
id: C18-L22
title: "Defender for Cloud and security posture"
course: C18
module: C18-M5
lesson_number: 22
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Brewbase has been deployed. How secure is it? Azure Defender for Cloud (formerly Azure Security Center) continuously evaluates resources against the Microsoft Cloud Security Benchmark and produces a secure score. The free foundational CSPM (Cloud Security Posture Management) tier is enabled by default and surfaces high-impact recommendations at no cost. Paid plans add workload protection (threat detection). This lesson uses the free tier to find and fix three high-impact recommendations, then checks the results with the open-source Prowler scanner as a second opinion.

## 2. Prerequisites

- Completed L21 (Log Analytics workspace created), L04 (Azure Policy)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Interpret the Defender for Cloud secure score and recommendation list
2. Distinguish foundational CSPM (free) from paid workload protection plans
3. Remediate three high-impact recommendations and confirm the score change
4. Run Prowler as a second-opinion scanner
5. Explain where Microsoft Sentinel and Entra ID Protection fit conceptually

## 4. Conceptual explanation

### Defender for Cloud tiers

| Tier | Cost | Features |
|---|---|---|
| **Foundational CSPM** (free) | No charge | Secure score, recommendations, Microsoft Cloud Security Benchmark |
| **Defender CSPM** (paid) | Per resource/hr | Attack paths, cloud security graph, governance, regulatory compliance reports |
| **Workload protection plans** | Per resource/hr | Threat detection (Defender for Servers, Storage, Containers, Key Vault, SQL) |

For Brewbase dev: use foundational CSPM only. Enable a trial of Defender CSPM to see attack paths, disable within the trial period.

### Secure score

Secure score is a percentage of maximum possible points. Each recommendation has a point value. Fixing high-point recommendations increases the score most.

```
Score = (sum of achieved points) / (sum of maximum points) × 100
```

### Common high-impact recommendations

| Recommendation | Fix |
|---|---|
| "Restrict access to storage accounts with firewall" | Disable public access; add private endpoint |
| "MFA should be enabled on accounts with owner permissions" | Enable security defaults or Conditional Access |
| "Key Vault should have purge protection enabled" | Set `--enable-purge-protection` |
| "Public network access should be disabled for PostgreSQL servers" | Set `--public-access disabled` |
| "NSG on subnets should restrict access from the internet" | Remove `AllowInternetInBound` allow rules |

### Prowler

Prowler is an open-source multi-cloud security scanner. Run against Azure:
```
prowler azure --subscription-ids <sub-id>
```
It outputs HTML and JSON reports covering identity, networking, storage, and databases.

## 5. Architecture and working principles

```mermaid
graph TD
    Resources[All Azure resources\nin the subscription] --> CSPM[Foundational CSPM\nfree]
    CSPM --> Score[Secure score\ne.g. 42/100]
    CSPM --> Recs[Recommendations:\nPublic storage, No MFA, Open NSG]
    Recs --> Fix[Remediate: add firewall, enable MFA, fix NSG]
    Fix --> ScoreIncrease[Score improves\nnext evaluation]
    Prowler[Prowler scanner] --> Resources
    Prowler --> Report[HTML report\nsecond opinion]
```

## 6. Real-world engineering examples

**Public storage caught by CSPM:** A startup deployed a storage account for a demo and left `--allow-blob-public-access true`. Defender for Cloud flagged it as a critical recommendation. The team fixed it, but audit logs showed the account had been accessed by an external IP 11 times before the fix. Without CSPM, the misconfiguration would have remained indefinitely.

**Prowler cross-check:** A financial services company ran Prowler weekly against their Azure subscription. Prowler flagged a Key Vault with no diagnostic settings — a recommendation not in their Defender for Cloud view because they had a custom exemption. Prowler had no knowledge of the exemption and flagged it anyway.

**Brewbase context:** The setup script for this lesson deliberately creates three weak resources: public blob access enabled, an NSG open on port 22 to 0.0.0.0/0, and a Key Vault without purge protection.

## 7. Technical demonstration

```bash
# 1. Check the secure score (requires a few minutes after resources are deployed)
az security secure-score show --name ascScore \
  --query "{score:properties.score.current,max:properties.score.max,percentage:properties.score.percentage}" -o table

# 2. List top 10 unhealthy recommendations
az security assessment list \
  --query "[?properties.status.code=='Unhealthy'] | sort_by(@, &properties.weight) | [-10:]
           | [].{name:displayName,severity:properties.metadata.severity,
                 weight:properties.weight}" -o table

# Fix 1: Disable public blob access on storage
SA_NAME=$(az storage account list \
  --resource-group brewbase-dev-data-rg --query "[0].name" -o tsv)
az storage account update \
  --name $SA_NAME --resource-group brewbase-dev-data-rg \
  --allow-blob-public-access false

# Fix 2: Close port 22 on the management NSG (replace with Bastion)
az network nsg rule delete \
  --resource-group brewbase-dev-network-rg \
  --nsg-name mgmt-nsg \
  --name Allow-SSH-Internet 2>/dev/null || \
az network nsg rule update \
  --resource-group brewbase-dev-network-rg \
  --nsg-name mgmt-nsg \
  --name Allow-SSH-Internet \
  --access Deny

# Fix 3: Enable purge protection on Key Vault
KV_NAME=$(az keyvault list \
  --resource-group brewbase-dev-data-rg --query "[0].name" -o tsv)
az keyvault update \
  --name $KV_NAME --resource-group brewbase-dev-data-rg \
  --enable-purge-protection true

# 3. Run Prowler (requires Python 3.11+)
# pip install prowler
# prowler azure --subscription-ids $(az account show --query id -o tsv) \
#   --output-formats html json --output-directory ./prowler-output

# 4. Force re-evaluation of recommendations (may take up to 24 hours for score update)
# Check in portal: Defender for Cloud > Recommendations > <recommendation> > Re-evaluate
```

## 8. Hands-on lab

See [labs/LAB22_Raise_Brewbase_secure_score/README.md](../labs/LAB22_Raise_Brewbase_secure_score/README.md).

**Goal:** Use Defender for Cloud to identify the three deliberately weak resources, fix them, run Prowler as a second opinion, and record the score change.

**Success criteria:**
- Three Defender recommendations show Healthy after remediation (or via Prowler)
- Prowler report shows the same three findings resolved
- Resource group deleted after the lab

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Enabling paid Defender plans during lab | Unexpected charges | Enable only foundational CSPM (free); disable any trial plans after the lab |
| Score does not update immediately | Same score after fixes | Score refreshes every 24 hours; use "Re-evaluate" per recommendation to trigger a faster check |
| Fixing the wrong resource | Recommendation still unhealthy | Defender links the recommendation to a specific resource; fix that exact resource |
| Prowler authentication failure | "No credentials found" | Run `az login` and ensure the SP has `Security Reader` on the subscription |
| Purge protection cannot be disabled after enabling | Cannot delete the vault for cleanup | Use a 7-day soft-delete retention; vault can be purged manually within the retention period |

## 10. Best practices

1. **Enable foundational CSPM on day one** — it is free and flags misconfigurations before they become incidents.
2. **Fix the highest-weight recommendations first** — the secure score weight reflects Microsoft's assessment of impact; focus on Critical and High severity.
3. **Use Prowler as a second opinion** — different scanners use different benchmarks; a finding in Prowler that is not in Defender for Cloud may be an exemption gap.
4. **Do not exempt recommendations without a compensating control** — exemptions reduce your score and blind the scanner; document why each exemption exists.
5. **Enable Defender for Containers in production** — container image scanning finds vulnerabilities at build time; without it, you are deploying and discovering vulnerabilities at runtime.

## 11. Knowledge check

1. Foundational CSPM in Defender for Cloud costs:
   a) Per resource per hour  b) Nothing — it is included with every subscription  c) Per user per month  d) Only when alerts fire

2. The secure score is calculated as:
   a) The number of healthy recommendations divided by total recommendations  b) The sum of achieved points divided by maximum points, expressed as a percentage  c) A fixed value Microsoft assigns based on account age  d) The number of unhealthy critical recommendations subtracted from 100

3. Prowler is:
   a) A Microsoft-managed scanner included with Defender for Cloud  b) An open-source multi-cloud security scanner  c) A log analysis tool for Activity Log  d) A network vulnerability scanner

4. A Defender for Cloud recommendation in "Unhealthy" state means:
   a) The resource has been attacked  b) The resource does not meet a specific security control from the benchmark  c) The resource is misconfigured and all traffic is blocked  d) The resource is unreachable

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Enable a Defender CSPM 30-day trial, navigate to Attack Paths, and identify any attack path involving the Brewbase resources. Disable the trial after exploring.
2. Create a custom Azure Policy initiative from the Defender for Cloud regulatory compliance dashboard (clone the Microsoft Cloud Security Benchmark) and assign it to the subscription.
3. Set up a Defender for Cloud email notification for critical recommendations so the security team receives daily summaries.

## 13. Lesson summary

Defender for Cloud's foundational CSPM tier is free and continuously evaluates resources against the Microsoft Cloud Security Benchmark. The secure score increases as recommendations are remediated. High-impact recommendations for Brewbase include public storage access, open NSG rules, and missing Key Vault purge protection. Prowler provides a second-opinion scan from the same Azure subscription. Microsoft Sentinel is the SIEM layer (beyond this lesson's scope); Entra ID Protection adds identity-based risk signals. Brewbase's secure score is now measurably higher with three remediated critical findings.

## 14. Further learning

- [Defender for Cloud overview](https://learn.microsoft.com/en-us/azure/defender-for-cloud/defender-for-cloud-introduction)
- [Secure score in Defender for Cloud](https://learn.microsoft.com/en-us/azure/defender-for-cloud/secure-score-security-controls)
- [Prowler open-source security tool](https://docs.prowler.cloud/)
- [Microsoft Sentinel overview](https://learn.microsoft.com/en-us/azure/sentinel/overview)
