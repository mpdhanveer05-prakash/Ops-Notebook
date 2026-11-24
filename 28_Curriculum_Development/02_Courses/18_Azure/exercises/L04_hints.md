# C18-L04 Practical Assignment Hints

**Task 1 — Policy initiative:**
- Create individual policy definitions first, then group them: `az policy set-definition create --name brewbase-baseline --definitions '[{"policyDefinitionId":"<id1>"},{"policyDefinitionId":"<id2>"}]'`
- Get the definition ID: `az policy definition show --name "brewbase-require-env-tag" --query id -o tsv`

**Task 2 — ReadOnly lock test:**
- Create a test resource group first; apply a ReadOnly lock; attempt `az storage account create`
- Expected error: `ScopeLocked` or `AuthorizationFailed` — the lock prevents writes

**Task 3 — Compliance summary:**
- `az policy state summarize --resource-group brewbase-dev-app-rg --query "policyAssignments[].{policy:policyAssignmentId,compliant:results.resourceDetails[?complianceState=='Compliant'].count|[0],noncompliant:results.resourceDetails[?complianceState=='NonCompliant'].count|[0]}"`
- Or use the Portal: Policy → Compliance for a visual dashboard
