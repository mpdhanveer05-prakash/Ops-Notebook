---
id: C21-L27
title: "Compliance as code and audit evidence"
course: C21
module: C21-M8
lesson_number: 27
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Compliance without automation is a manual snapshot: a spreadsheet filled out the week before an audit that reflects the state of the system at that one moment. Compliance as code runs continuously: each control check runs in the pipeline or on a schedule, evidence is generated automatically, and the compliance posture is live. This lesson automates CIS Kubernetes Benchmark checks for Brewbase using kube-bench and Kubescape, maps findings to compliance controls, and builds an evidence pack that answers the auditor's questions without a single manual screenshot.

## 2. Prerequisites

- C21-L18: Policy as code with OPA, Rego and Conftest
- C21-L19: Admission control with OPA Gatekeeper

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Run kube-bench and Kubescape against a Brewbase cluster and interpret findings
2. Map tool findings to compliance control frameworks (CIS, NIST, SOC 2)
3. Generate and package audit evidence from automated compliance scans
4. Implement a compliance-as-code pipeline that produces evidence on every merge

## 4. Conceptual explanation

### Compliance frameworks and their controls

| Framework | Audience | Key areas |
|---|---|---|
| **CIS Kubernetes Benchmark** | Platform/security engineers | Node configuration, API server flags, RBAC, network policy |
| **NIST SP 800-53** | Government contractors, enterprise | Access control, audit logging, configuration management |
| **SOC 2 Type II** | SaaS providers | Availability, confidentiality, security, processing integrity |
| **ISO 27001** | Enterprise | Information security management system |
| **PCI DSS** | Payment processors | Cardholder data protection |

For Brewbase (a SaaS application handling payments), the primary frameworks are CIS Kubernetes Benchmark for infrastructure posture and SOC 2 Type II for the customer-facing audit.

### kube-bench

kube-bench runs the CIS Kubernetes Benchmark checks against a cluster's node and control-plane configuration. It checks:
- API server flags (audit logging, anonymous auth, insecure port)
- etcd configuration (TLS, certificates)
- kubelet configuration (read-only port, anonymous auth)
- RBAC (least privilege, default ServiceAccount tokens)
- Network policies

```bash
# Run kube-bench as a Kubernetes Job
kubectl apply -f https://raw.githubusercontent.com/aquasecurity/kube-bench/main/job.yaml

# Get results
kubectl logs job/kube-bench

# PASS, WARN, FAIL summary:
# [FAIL] 1.2.1 Ensure that the --anonymous-auth argument is set to false
# [PASS] 1.2.2 Ensure that the --token-auth-file parameter is not set
# [WARN] 1.2.19 Ensure that the --audit-log-path argument is set
```

### Kubescape

Kubescape scans Kubernetes clusters, manifests, and Helm charts against multiple frameworks (NSA-CISA, MITRE ATT&CK, CIS). It provides a risk score, control mapping, and remediation guidance.

```bash
# Install Kubescape
curl -s https://raw.githubusercontent.com/kubescape/kubescape/master/install.sh | /bin/bash

# Scan the cluster against NSA-CISA framework
kubescape scan framework nsa --enable-host-scan --verbose

# Scan against CIS benchmark
kubescape scan framework cis-eks-t1.2.0

# Scan a specific namespace
kubescape scan --include-namespaces brewbase-production

# Scan YAML manifests before deploy
kubescape scan k8s/manifests/

# Output JSON for evidence collection
kubescape scan framework nsa --format json --output kubescape-report.json
```

### Control mapping

Mapping tool findings to compliance controls creates the bridge between engineering and audit:

| kube-bench / Kubescape finding | CIS control | SOC 2 CC | NIST SP 800-53 |
|---|---|---|---|
| Anonymous auth enabled | CIS 1.2.1 | CC6.1 | AC-3, IA-5 |
| Audit logging disabled | CIS 1.2.19 | CC7.2 | AU-2, AU-9 |
| Privileged container running | CIS 5.2.1 | CC6.6 | CM-7 |
| No network policy | CIS 5.3.2 | CC6.6 | SC-7 |
| Writable root filesystem | CIS 5.1.1 | CC6.6 | CM-7 |

### Evidence pack structure

An audit evidence pack must be reproducible and timestamped:

```
audit-evidence/
  2026-11-24/
    README.md                    # evidence index
    kube-bench/
      job-output.txt             # raw kube-bench output
      summary.json               # pass/fail counts per section
      findings-remediated.md     # acknowledged findings with remediation
    kubescape/
      nsa-framework-report.json  # Kubescape JSON report
      risk-score.txt             # overall risk score
      failed-controls.csv        # controls that failed
    admission-policy/
      gatekeeper-constraints.yaml  # active constraints
      kyverno-policies.yaml        # active policies
      policy-reports.json          # Kubernetes PolicyReport CRs
    secrets/
      bao-audit-log-sample.json   # OpenBao audit log (last 24h)
      externalsecrets-status.txt  # all ExternalSecrets SecretSynced
    network/
      networkpolicies-list.txt    # all network policies
      falco-alerts-24h.json       # Falco alert summary last 24h
    signatures/
      cosign-verify-output.txt    # image signature verification
```

### Compliance pipeline

```yaml
# .github/workflows/compliance.yml
name: Compliance evidence collection
on:
  schedule:
    - cron: '0 2 * * 1'  # Weekly, Monday 2 AM
  workflow_dispatch:

permissions:
  contents: write  # to push evidence to the evidence branch
  id-token: write  # for OIDC auth to cluster

jobs:
  collect-evidence:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Run kube-bench
        run: |
          kubectl apply -f kube-bench-job.yaml
          kubectl wait --for=condition=complete job/kube-bench --timeout=300s
          kubectl logs job/kube-bench > audit-evidence/kube-bench-output.txt

      - name: Run Kubescape
        run: |
          kubescape scan framework nsa \
            --format json \
            --output audit-evidence/kubescape-nsa-$(date +%Y%m%d).json

      - name: Collect policy reports
        run: |
          kubectl get policyreport --all-namespaces -o json \
            > audit-evidence/policy-reports-$(date +%Y%m%d).json

      - name: Collect secret sync status
        run: |
          kubectl get externalsecret --all-namespaces -o wide \
            > audit-evidence/externalsecrets-status.txt

      - name: Archive evidence
        uses: actions/upload-artifact@v4
        with:
          name: compliance-evidence-$(date +%Y%m%d)
          path: audit-evidence/
          retention-days: 365  # retain for 1 year
```

## 5. Architecture and working principles

```mermaid
graph TD
    CLUSTER[Kubernetes cluster\nBrewbase production]
    BENCH[kube-bench\nCIS checks on nodes]
    KUBESCAPE[Kubescape\nNSA/CIS framework scan]
    POLICY[Policy reports\nGatekeeper + Kyverno]
    FALCO[Falco\nalert history]
    EVIDENCE[Evidence pack\ntimestamped, versioned]
    PIPELINE[Compliance pipeline\nweekly GitHub Actions]
    AUDITOR[Auditor]

    CLUSTER --> BENCH --> EVIDENCE
    CLUSTER --> KUBESCAPE --> EVIDENCE
    CLUSTER --> POLICY --> EVIDENCE
    CLUSTER --> FALCO --> EVIDENCE
    PIPELINE --> EVIDENCE
    EVIDENCE --> AUDITOR

    style EVIDENCE fill:#1565c0,color:#fff
    style PIPELINE fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The SOC 2 audit that took 3 months:** A team preparing for their first SOC 2 Type II audit spent 3 months manually collecting evidence: screenshots of cluster dashboards, exported RBAC YAML files, manually run scan outputs. The auditor requested evidence for a different date range. The team had to re-run everything manually. Post-audit: compliance pipeline built that runs weekly and archives timestamped evidence to an S3 bucket; subsequent audits required a URL and a date range.

**The CIS finding that was already fixed:** Kubescape reported `C-0040: Privileged container` for a Brewbase namespace. The finding was for a monitoring agent (Datadog) that required privileged access. The team wrote a Kubescape exception (`exceptions.json`) for the specific workload, with a justification comment. The exception was reviewed and approved by the security team and tracked in a Jira ticket. The auditor reviewed the exception and accepted it as a risk acceptance with compensating controls documented.

**The network policy gap:** kube-bench check 5.3.2 "Ensure that all Namespaces have Network Policies defined" failed for 4 non-system namespaces. The team added network policies to all missing namespaces. kube-bench re-ran the following week (from the compliance pipeline) and all 4 passed. The evidence pack for the subsequent audit showed both the initial failure and the remediation date — a stronger evidence story than a clean scan from day one.

## 7. Technical demonstration

```bash
# --- Run kube-bench ---
# Apply the kube-bench job (auto-detects the Kubernetes version and node type)
kubectl apply -f - << 'EOF'
apiVersion: batch/v1
kind: Job
metadata:
  name: kube-bench
spec:
  template:
    spec:
      hostPID: true
      containers:
        - name: kube-bench
          image: aquasec/kube-bench:latest
          command: ["kube-bench"]
          args: ["--json"]
          volumeMounts:
            - name: var-lib-cni
              mountPath: /var/lib/cni
              readOnly: true
            - name: etc-kubernetes
              mountPath: /etc/kubernetes
              readOnly: true
            - name: var-lib-etcd
              mountPath: /var/lib/etcd
              readOnly: true
      restartPolicy: Never
      volumes:
        - name: var-lib-cni
          hostPath:
            path: /var/lib/cni
        - name: etc-kubernetes
          hostPath:
            path: /etc/kubernetes
        - name: var-lib-etcd
          hostPath:
            path: /var/lib/etcd
EOF

kubectl wait --for=condition=complete job/kube-bench --timeout=300s

# Save evidence
kubectl logs job/kube-bench > audit-evidence/kube-bench-$(date +%Y%m%d).txt

# View summary
kubectl logs job/kube-bench | grep -E "^\[PASS\]|^\[FAIL\]|^\[WARN\]" | \
  sort | uniq -c | sort -rn

# --- Run Kubescape ---
kubescape scan framework nsa \
  --include-namespaces brewbase-production \
  --format json \
  --output audit-evidence/kubescape-nsa-$(date +%Y%m%d).json

# Human-readable summary
kubescape scan framework nsa \
  --include-namespaces brewbase-production \
  --format pretty-printer

# C-0030 (host network access)
# C-0040 (privileged container)
# C-0046 (network policy)

# --- Collect policy reports ---
kubectl get policyreport --all-namespaces -o json > \
  audit-evidence/policy-reports-$(date +%Y%m%d).json

# Summary: failed controls
kubectl get policyreport --all-namespaces -o json | jq '
  [.items[].results[] | select(.result == "fail")] |
  group_by(.policy) |
  map({policy: .[0].policy, count: length})'

# --- Collect ExternalSecret status ---
kubectl get externalsecret --all-namespaces -o wide > \
  audit-evidence/externalsecrets-$(date +%Y%m%d).txt

# Check all are SecretSynced
kubectl get externalsecret --all-namespaces -o json | jq '
  .items[] | {
    name: .metadata.name,
    namespace: .metadata.namespace,
    status: .status.conditions[0].type,
    reason: .status.conditions[0].reason
  }'

# --- Collect network policies ---
kubectl get networkpolicies --all-namespaces -o yaml > \
  audit-evidence/networkpolicies-$(date +%Y%m%d).yaml

# Check for namespaces without network policies
kubectl get namespaces -o jsonpath='{.items[*].metadata.name}' | \
  tr ' ' '\n' | while read ns; do
    count=$(kubectl get networkpolicies -n "$ns" --no-headers 2>/dev/null | wc -l)
    echo "$ns: $count network policies"
  done

# --- Generate evidence README ---
cat > audit-evidence/README.md << EOF
# Brewbase Compliance Evidence Pack
Date: $(date +%Y-%m-%d)
Cluster: brewbase-kind
Frameworks: CIS Kubernetes Benchmark v1.9, NSA-CISA Kubernetes Hardening Guidance

## Files
- kube-bench-$(date +%Y%m%d).txt: CIS Kubernetes Benchmark scan results
- kubescape-nsa-$(date +%Y%m%d).json: Kubescape NSA framework scan
- policy-reports-$(date +%Y%m%d).json: Kubernetes PolicyReport CRs (Kyverno)
- externalsecrets-$(date +%Y%m%d).txt: ExternalSecret sync status
- networkpolicies-$(date +%Y%m%d).yaml: All network policies

## kube-bench summary
$(kubectl logs job/kube-bench | grep -E "^== Summary" -A5)

## Kubescape risk score
$(kubescape scan framework nsa --include-namespaces brewbase-production 2>/dev/null | grep "Risk score")
EOF

echo "Evidence pack written to: audit-evidence/"
ls -la audit-evidence/
```

## 8. Hands-on lab

See [labs/LAB27_compliance/README.md](../labs/LAB27_compliance/README.md).

**Goal:** Run kube-bench and Kubescape against Brewbase's kind cluster, remediate the top 3 findings, generate a timestamped evidence pack, and write a control mapping table linking findings to CIS, NIST, and SOC 2 controls.

**Success criteria:**
- kube-bench run with output saved and summarised
- Kubescape run against NSA and CIS frameworks with risk score
- Top 3 findings remediated; re-scan confirms PASS
- Evidence pack with README, files, and control mapping table

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| kube-bench fails on managed Kubernetes | Access to `/etc/kubernetes` denied | Use the managed Kubernetes specific job (`job-eks.yaml`, `job-gke.yaml`) |
| Kubescape reports false positives for expected privileged pods | Noisy results | Write exceptions with justification in `exceptions.json` |
| Evidence pack not timestamped | Cannot prove when evidence was collected | Always suffix files with `$(date +%Y%m%d)`; include the generation timestamp in README |

## 10. Best practices

1. **Run compliance scans on a schedule, not just before audits** — weekly scans provide a continuous posture and trend over time.
2. **Archive evidence with a 1-year retention** — SOC 2 Type II covers a 12-month observation period; evidence must be available for the entire period.
3. **Write exceptions with justifications** — a finding with an exception and justification is better evidence than no finding; it shows the control was considered.
4. **Map every tool finding to a control** — auditors don't understand tool output; they understand controls. The control mapping table translates the two.
5. **Include remediation evidence** — a scan showing FAIL followed by a scan showing PASS, with the remediation commit in between, is the strongest evidence of a working control.

## 11. Knowledge check

1. kube-bench checks are based on:
   a) Falco rules adapted for Kubernetes
   b) The CIS Kubernetes Benchmark, checking API server flags, kubelet configuration, RBAC, and network policies
   c) OWASP Kubernetes Top 10 security risks
   d) The team's own custom compliance requirements

2. The key difference between CIS Kubernetes Benchmark and SOC 2 is:
   a) CIS is a tool; SOC 2 is a manual process
   b) CIS is a technical hardening benchmark for Kubernetes configuration; SOC 2 is an audit framework covering security, availability, and confidentiality as a service
   c) SOC 2 covers only cloud services; CIS covers only on-premises clusters
   d) CIS is for developers; SOC 2 is for infrastructure engineers

3. When kube-bench reports a finding as `[WARN]` rather than `[FAIL]`, it means:
   a) The check is not applicable to this Kubernetes version
   b) The check requires manual review and cannot be automated; the finding may or may not be a problem
   c) The finding is a minor issue that does not affect compliance
   d) The check ran but the target configuration was inaccessible

4. Including both a failed scan and a later passing scan in an evidence pack (with the remediation commit) is valuable because:
   a) It shows the team ran the tool twice
   b) It demonstrates a working control lifecycle: detection, remediation, and verification — stronger evidence than a clean scan alone
   c) Auditors require two scans to validate the tool
   d) The first scan establishes the baseline; the second shows the current state

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Build a compliance control matrix for Brewbase: list 10 CIS Kubernetes Benchmark controls, the kube-bench check ID, the Kubescape control ID (if any), and the SOC 2 trust service criterion (CC6.x) that it supports. Explain why each control is relevant to Brewbase as a payment-handling application.
2. Research OSCAL (Open Security Controls Assessment Language). How does it differ from manually maintained control mapping tables? Design how Brewbase's compliance evidence pack could be structured as OSCAL SSP (System Security Plan) documents instead of a folder of scan outputs.
3. Write a GitHub Actions workflow that runs the compliance evidence collection on a weekly schedule, fails the pipeline if any kube-bench checks in section 5 (Kubernetes policies) are `FAIL`, and uploads the evidence as a GitHub Actions artifact with 1-year retention.

## 13. Lesson summary

Compliance as code replaces manual evidence collection with automated, scheduled scans. kube-bench checks node and control-plane configuration against the CIS Kubernetes Benchmark. Kubescape maps cluster posture to NSA-CISA and CIS frameworks with a risk score. Evidence packs must be timestamped, archived with 1-year retention, and include a control mapping table that translates tool findings to auditor-readable compliance controls. Findings with documented exceptions and justifications are stronger evidence than clean scans with no explanation. Build the evidence pipeline before the audit, not during it.

## 14. Further learning

- [kube-bench](https://github.com/aquasecurity/kube-bench) — CIS Kubernetes Benchmark tool
- [Kubescape](https://kubescape.io/) — multi-framework Kubernetes security scanner
- [CIS Kubernetes Benchmark](https://www.cisecurity.org/benchmark/kubernetes) — the reference document
- [NIST SP 800-53 Rev 5](https://csrc.nist.gov/publications/detail/sp/800-53/rev-5/final) — security and privacy controls
- [SOC 2 Trust Services Criteria](https://us.aicpa.org/content/dam/aicpa/interestareas/frc/assuranceadvisoryservices/downloadabledocuments/trust-services-criteria.pdf) — TSC reference
