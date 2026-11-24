---
id: C21-L28
title: "Security incident response for cloud-native systems"
course: C21
module: C21-M8
lesson_number: 28
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

A security incident in a cloud-native system is different from a traditional server breach: containers are ephemeral (the evidence may be gone before you investigate), pods share kernel resources, the attack surface spans the CI/CD pipeline and the registry, and the blast radius can span namespaces or the entire cluster. This lesson applies NIST SP 800-61 Rev. 3 to a Brewbase crypto-miner incident: detecting the attack with Falco, preserving forensic evidence from a live container, containing the compromise, eradicating it, and recovering safely.

## 2. Prerequisites

- C21-L26: Runtime threat detection with Falco
- C21-L17: Troubleshooting an attack on the pipeline

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply NIST SP 800-61 Rev. 3 phases to a cloud-native incident
2. Preserve forensic evidence from a live container before termination
3. Contain a compromised namespace without disrupting other services
4. Conduct an eradication and recovery sequence that is safe for production

## 4. Conceptual explanation

### NIST SP 800-61 Rev. 3 — cloud-native adaptation

NIST SP 800-61 defines four phases: Preparation, Detection & Analysis, Containment/Eradication/Recovery, and Post-Incident Activity. In cloud-native systems:

| Phase | Traditional IR | Cloud-Native adaptation |
|---|---|---|
| **Preparation** | Incident response plan, contact list | Falco rules, Kubernetes audit log, forensic tooling pre-staged |
| **Detection** | SIEM alert, IDS event | Falco alert, Kubernetes audit log anomaly, ESO sync failure |
| **Analysis** | Server log review, disk image | Container process tree, pod events, registry access log, Falco alert timeline |
| **Containment** | Block IP, isolate server | Add egress-deny NetworkPolicy, cordon the node, quarantine the pod |
| **Eradication** | Remove malware, patch | Terminate compromised pod, revoke Vault leases, rotate credentials |
| **Recovery** | Restore from backup | Redeploy from clean image, verify signatures, run compliance scan |
| **Post-incident** | Lessons learned | Falco rule tuned, admission policy tightened, runbook updated |

### Preserving evidence from a live container

Containers are ephemeral. Evidence must be collected before the pod is terminated.

```bash
# Capture container state without disrupting it
# 1. Snapshot running processes
kubectl exec <compromised-pod> -n <namespace> -- ps auxf \
  > forensics/processes-$(date +%s).txt

# 2. Capture open network connections
kubectl exec <compromised-pod> -n <namespace> -- ss -tupn \
  > forensics/netstat-$(date +%s).txt

# 3. Capture environment variables (may reveal stolen credentials)
kubectl exec <compromised-pod> -n <namespace> -- env \
  > forensics/env-$(date +%s).txt

# 4. Capture file system differences from the base image
docker diff <container-id> > forensics/fs-diff-$(date +%s).txt

# 5. Export the container filesystem
docker export <container-id> | gzip > forensics/container-fs-$(date +%s).tar.gz

# 6. Capture Kubernetes events for the pod
kubectl get events -n <namespace> \
  --field-selector involvedObject.name=<pod-name> \
  > forensics/k8s-events-$(date +%s).txt

# 7. Capture Falco alert history
kubectl logs -n falco -l app.kubernetes.io/name=falco \
  --since=1h > forensics/falco-alerts-$(date +%s).txt
```

### Containment tactics

```bash
# Option 1: Add an egress-deny NetworkPolicy to isolate the namespace
kubectl apply -f - << 'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: quarantine-brewbase
  namespace: brewbase-production
spec:
  podSelector:
    matchLabels:
      quarantine: "true"  # label the compromised pod
  policyTypes:
    - Ingress
    - Egress
  # No ingress/egress rules = deny all traffic
EOF

# Label the compromised pod
kubectl label pod <compromised-pod> -n brewbase-production quarantine=true

# Option 2: Cordon the node (no new pods scheduled here)
kubectl cordon <node-name>

# Option 3: Delete the compromised pod immediately (after evidence collection)
kubectl delete pod <compromised-pod> -n brewbase-production --grace-period=0
```

### Vault credential revocation

When a compromise is detected, all credentials issued to the compromised service must be revoked:

```bash
# Revoke all leases for the compromised service (by prefix)
bao lease revoke -prefix auth/kubernetes/login/brewbase-production:orders-api/

# Revoke all database credentials issued to the compromised service
bao lease revoke -prefix database/creds/orders-api-role/

# Revoke the AppRole secret ID if AppRole auth was used
bao write auth/approle/role/orders-api/secret-id-accessor/destroy \
  secret_id_accessor=<ACCESSOR>

# Rotate the database root credential immediately
bao write database/rotate-root/brewbase-postgres

# Check audit log for all requests from the compromised token
bao audit list
# → Review /tmp/bao-audit.log for the compromised token's secret_id or accessor
```

### Image forensics

```bash
# Check the registry for unexpected pushes after the incident timeframe
# (using the registry's event log or a cosign transparency log query)

# Verify the compromised image against the cosign signature
cosign verify \
  --certificate-identity "https://github.com/brewbase/app/.github/workflows/release.yml@refs/heads/main" \
  --certificate-oidc-issuer "https://token.actions.githubusercontent.com" \
  ghcr.io/brewbase/orders-api:latest

# Check the SBOM for unexpected components
syft ghcr.io/brewbase/orders-api:latest -o cyclonedx-json | \
  jq '.components[] | select(.name | test("xmrig|miner|cryptonight"))'
```

## 5. Architecture and working principles

```mermaid
sequenceDiagram
    participant FALCO as Falco
    participant ONCALL as On-call engineer
    participant FORENSIC as Evidence collection
    participant CONTAIN as Containment
    participant BAO as OpenBao
    participant REGISTRY as Container registry

    FALCO->>ONCALL: Alert: Crypto miner detected (orders-api)
    ONCALL->>FORENSIC: Collect: processes, netstat, env, fs-diff
    ONCALL->>CONTAIN: Apply quarantine NetworkPolicy
    ONCALL->>CONTAIN: Label pod quarantine=true
    ONCALL->>BAO: Revoke all orders-api leases
    ONCALL->>BAO: Rotate database root credential
    ONCALL->>REGISTRY: Verify image signature
    ONCALL->>CONTAIN: Delete compromised pod
    ONCALL->>CONTAIN: Redeploy from clean image (verified)
    ONCALL->>CONTAIN: Run compliance scan (kube-bench, Kubescape)
```

## 6. Real-world engineering examples

**The crypto-miner that evaded detection for 6 days:** A container with an RCE vulnerability was used to drop XMRig. Because the Falco rule was set to `INFORMATIONAL` priority and the PagerDuty alert threshold was `WARNING`, the alert went to Slack only. No one was monitoring Slack at 2 AM. By the time the cloud cost anomaly triggered a business alert, the miner had been running for 6 days. Post-incident: Falco crypto-miner rule priority set to `CRITICAL`; PagerDuty integration at `WARNING`; weekend on-call rotation reviewed.

**The forensic evidence lost to auto-eviction:** An engineer received a Falco alert for a compromised pod. They intended to collect forensic evidence before terminating it. While they were reading the runbook, Kubernetes evicted the pod from the node (the node was under memory pressure). All forensic evidence was lost. Post-incident: a pre-staged forensic collection script committed to the incident response repository; on-call runbook updated with "collect evidence FIRST, before anything else."

**The lateral movement that the NetworkPolicy stopped:** An attacker compromised the scraping service and tried to access the orders-api (`http://orders-api/api/orders`) to steal order data. The default-deny NetworkPolicy (auto-generated by Kyverno, C21-L20) blocked the connection. Falco detected the outbound connection attempt from the scraping service's pod. The attacker had no egress path to the orders API. The incident was contained to the scraping service namespace.

## 7. Technical demonstration

```bash
# Setup: inject a simulated crypto-miner into Brewbase orders-api
kubectl exec orders-api-xxx -n brewbase-production -- \
  bash -c "echo 'xmrig --mining-threads 4' | bash" 2>&1 || true

# Falco fires: "Crypto miner detected (proc=xmrig container=orders-api)"

# --- PHASE 1: DETECT ---
# Review Falco alerts
kubectl logs -n falco -l app.kubernetes.io/name=falco --tail=20 | grep -i "miner\|xmrig"

# Get the compromised pod name
COMPROMISED_POD=$(kubectl get pods -n brewbase-production \
  -l app=orders-api -o name | head -1 | cut -d/ -f2)

echo "Compromised pod: $COMPROMISED_POD"

# --- PHASE 2: COLLECT EVIDENCE ---
mkdir -p forensics/$(date +%Y%m%d_%H%M%S)
EVIDENCE_DIR="forensics/$(date +%Y%m%d_%H%M%S)"

# Processes
kubectl exec "$COMPROMISED_POD" -n brewbase-production -- ps auxf \
  > "$EVIDENCE_DIR/processes.txt" 2>&1

# Network connections
kubectl exec "$COMPROMISED_POD" -n brewbase-production -- ss -tupn \
  > "$EVIDENCE_DIR/netstat.txt" 2>&1

# Environment variables
kubectl exec "$COMPROMISED_POD" -n brewbase-production -- env \
  > "$EVIDENCE_DIR/environment.txt" 2>&1

# Kubernetes events
kubectl get events -n brewbase-production \
  --field-selector "involvedObject.name=$COMPROMISED_POD" \
  > "$EVIDENCE_DIR/k8s-events.txt"

# Falco alert history
kubectl logs -n falco -l app.kubernetes.io/name=falco --since=2h \
  > "$EVIDENCE_DIR/falco-alerts.txt"

echo "Evidence collected: $EVIDENCE_DIR"
ls -la "$EVIDENCE_DIR"

# --- PHASE 3: CONTAIN ---
# Add quarantine network policy
kubectl apply -f - << EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: quarantine-orders-api
  namespace: brewbase-production
spec:
  podSelector:
    matchLabels:
      quarantine: "true"
  policyTypes: [Ingress, Egress]
EOF

kubectl label pod "$COMPROMISED_POD" -n brewbase-production quarantine=true

echo "Pod quarantined: $COMPROMISED_POD"
kubectl get pod "$COMPROMISED_POD" -n brewbase-production --show-labels

# --- PHASE 4: ERADICATE ---
# Revoke Vault credentials for orders-api
bao lease revoke -prefix database/creds/orders-api-role/
echo "Vault leases revoked for orders-api-role"

# Force ESO to issue new credentials after rotation
bao write database/rotate-root/brewbase-postgres

# Delete the compromised pod
kubectl delete pod "$COMPROMISED_POD" -n brewbase-production --grace-period=0
echo "Compromised pod deleted"

# --- PHASE 5: RECOVER ---
# Verify the base image signature before redeployment
cosign verify \
  --certificate-identity "https://github.com/brewbase/app/.github/workflows/release.yml@refs/heads/main" \
  --certificate-oidc-issuer "https://token.actions.githubusercontent.com" \
  ghcr.io/brewbase/orders-api:latest 2>&1 | head -5

# Remove quarantine network policy
kubectl delete networkpolicy quarantine-orders-api -n brewbase-production

# Trigger rollout (Kubernetes creates a new pod from the clean image)
kubectl rollout restart deployment/orders-api -n brewbase-production
kubectl rollout status deployment/orders-api -n brewbase-production

echo "orders-api redeployed from clean image"

# --- VERIFY ---
kubectl get pods -n brewbase-production -l app=orders-api
kubectl get externalsecret orders-api-db-creds -n brewbase-production

# Run compliance scan
kubescape scan framework nsa --include-namespaces brewbase-production

echo "Incident response complete. Write post-incident report."
```

## 8. Hands-on lab

See [labs/LAB28_incident_response/README.md](../labs/LAB28_incident_response/README.md).

**Goal:** Starting from a Brewbase cluster with a simulated crypto-miner in the orders-api pod (Falco alert firing), complete all five NIST SP 800-61 phases: detect, collect evidence, contain, eradicate, recover. Write a post-incident report.

**Success criteria:**
- Falco alert identified and triaged
- Forensic evidence collected before pod termination
- Quarantine NetworkPolicy applied; compromised pod isolated
- Vault leases revoked; database root credential rotated
- orders-api redeployed from verified clean image
- Post-incident report with: timeline, root cause, impact, remediation, control improvements

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Terminating the pod before collecting evidence | Forensic evidence lost | Evidence collection always comes first; automate with a script |
| Not revoking Vault leases | Compromised credentials still valid | Revoke by prefix immediately on containment |
| Redeploying without verifying the image signature | Same malicious image may be redeployed | Always run `cosign verify` before redeployment |

## 10. Best practices

1. **Evidence collection before containment** — container filesystems are ephemeral; collect `ps`, `netstat`, `env`, and `fs-diff` before termination.
2. **Automate the first 5 minutes** — a forensic collection script committed to the runbook repository removes hesitation under pressure.
3. **Revoke-and-rotate immediately** — a compromised pod may have exfiltrated credentials; revoke all Vault leases and rotate root credentials immediately.
4. **Verify image signatures before redeployment** — if the attack came through the pipeline, the image may be compromised; verify before redeploying.
5. **Write the post-incident report within 48 hours** — the team's memory of the timeline is sharpest immediately after the incident.

## 11. Knowledge check

1. In cloud-native incident response, evidence must be collected before pod termination because:
   a) Kubernetes audit logs are deleted when a pod is terminated
   b) Container filesystems are ephemeral; when a pod is deleted, the container filesystem, running processes, and in-memory state are destroyed
   c) NIST SP 800-61 requires a minimum 24-hour evidence retention before containment
   d) The container registry may delete the image if the pod is not running

2. The correct containment action after detecting a crypto-miner in a Brewbase pod is:
   a) Immediately delete the pod to stop the attack as fast as possible
   b) Collect forensic evidence first, then apply a NetworkPolicy to isolate the pod from egress
   c) Cordon the node and schedule an emergency maintenance window
   d) Update the Kubernetes admission policy to prevent future deployments of that image

3. `bao lease revoke -prefix database/creds/orders-api-role/` performs:
   a) Revoking the OpenBao role itself, preventing future credential generation
   b) Revoking all currently-active dynamic database credentials issued under the `orders-api-role` prefix, invalidating them in PostgreSQL
   c) Revoking the Vault root token
   d) Revoking the ESO ServiceAccount's access to Vault

4. The post-incident activity phase in NIST SP 800-61 Rev. 3 is valuable primarily because:
   a) It is required for regulatory compliance
   b) It systematically identifies root causes and control gaps, feeding improvements back into the preparation phase before the next incident
   c) It allows the team to bill for incident response time
   d) It documents the attack for submission to law enforcement

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a 1-page incident response runbook for the crypto-miner scenario. The runbook should cover: (a) detection trigger (Falco alert), (b) evidence collection commands (copy-paste ready), (c) containment commands, (d) eradication commands, (e) recovery steps, (f) verification steps. Format it as a numbered checklist that an on-call engineer can follow at 2 AM.
2. Research eBPF-based forensics tools (Tetragon, Tracee). How do they differ from Falco? What additional forensic data do they capture (process tree, file access, network connections with PIDs)? Design how Tetragon or Tracee would complement Falco in the Brewbase detection and forensics stack.
3. Simulate a data exfiltration incident (instead of a crypto-miner): a compromised pod making HTTP requests to an external IP with the contents of mounted secrets files. Write the Falco rule that detects this, the network policy that contains it, and the ESO reconfiguration that ensures the exfiltrated credentials are invalidated within 5 minutes.

## 13. Lesson summary

Cloud-native incident response adapts NIST SP 800-61 to ephemeral containers: evidence must be collected before pod termination, containment uses NetworkPolicies rather than firewall rules, and eradication includes Vault lease revocation and image signature verification. The five phases — Detect (Falco), Collect (ps/netstat/env/fs-diff), Contain (NetworkPolicy + quarantine label), Eradicate (delete pod + revoke leases + rotate credentials), Recover (verify image + redeploy) — must be practiced before they are needed. Automate the first 5 minutes; evidence collection scripts committed to the runbook repository remove hesitation under pressure.

## 14. Further learning

- [NIST SP 800-61 Rev. 3](https://csrc.nist.gov/publications/detail/sp/800-61/3/final) — incident handling guide
- [Kubernetes incident response](https://kubernetes.io/docs/tasks/debug/debug-cluster/) — cluster debugging reference
- [Falco incident response](https://falco.org/blog/falco-incident-response/) — using Falco in IR
- [Tetragon](https://tetragon.io/) — eBPF-based security observability
- [Tracee](https://github.com/aquasecurity/tracee) — eBPF runtime security and forensics
