---
id: C15-L37
course: C15
module: C15-M9
title: A production-style Kubernetes environment and readiness review
level: advanced
type: hands-on
estimated_minutes: 180
prerequisites: [C15-L29, C15-L31, C15-L35]
environment: local-k8s
cost: "Free"
tools: ["kubectl 1.32+", "kind 0.27+"]
diagrams: []
labs: [C15-LAB37]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# A production-style Kubernetes environment and readiness review

## 1. Lesson introduction

It is the week before the Brewbase go-live. The cluster has been built, the application deploys, and everyone is reasonably confident. Then the platform team runs a readiness review. They find: two Deployments have no PodDisruptionBudget; the orders service has no readiness probe; every pod runs as root with `allowPrivilegeEscalation: true`; there are no NetworkPolicies; CPU limits are either missing or set so low that the app is throttled under load; and the monitoring stack has no alert for certificate expiry.

None of these failures was visible during development. The cluster was always up, pods always rescheduled, certificates were months away from expiry, and no one ever tried to drain a node. Production is different: nodes are drained during upgrades, certificates expire, load arrives all at once, and an attacker probes for privilege escalation paths.

This lesson is the culmination of the C15 Kubernetes course. You assemble a production-style Brewbase environment combining GitOps, Gateway API with TLS, pod security, NetworkPolicies, autoscaling, monitoring, and backups. You then audit it against a production-readiness checklist, diagnose and fix seeded defects, and produce a written readiness review report.

**The problem this lesson solves:** shipping a cluster that works in demo conditions but fails in production.

## 2. Prerequisites

- [C15-L29](L29_GitOps_Principles_And_Argo_CD.md): GitOps with Argo CD; reconciliation and sync.
- [C15-L31](L31_Progressive_Delivery_With_Argo_Rollouts.md): progressive delivery and rollout strategy.
- [C15-L35](L35_Etcd_Backup_Restore_And_Control_Plane_Recovery.md): etcd backups and control-plane recovery.

**Self-check:**

1. What does a PodDisruptionBudget protect? (It limits voluntary disruptions, ensuring at least N pods of a Deployment remain available during node drains or other voluntary evictions.)
2. What is `Pod Security Admission` in `restricted` mode? (It enforces the restricted pod security standard: no privileged containers, no host namespace sharing, non-root user required, read-only root filesystem encouraged.)
3. What is an Argo CD Application? (A CR that declares a Git source (repo + path + revision) and a destination (cluster + namespace); Argo CD continuously reconciles the cluster to match the source.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Assemble a production-style environment for Brewbase combining GitOps, Gateway API with TLS, pod security, NetworkPolicies, autoscaling, monitoring and backups.
2. Review a cluster and application against a production-readiness checklist and prioritise the gaps by risk.
3. Diagnose and fix seeded readiness defects and record them as findings with evidence.
4. Estimate per-namespace resource cost with OpenCost and propose right-sizing actions.

## 4. Conceptual explanation

### 4.1 The production-readiness checklist

A readiness review checks twelve areas. Each finding is classified by risk: **Critical** (blocks go-live), **High** (must fix within 1 sprint), **Medium** (fix within 1 quarter), **Low** (improvement; fix as capacity allows).

| Area | Key questions | Typical finding |
|---|---|---|
| **Replicas and PDBs** | Does every Deployment have ≥2 replicas? Is there a PDB with `minAvailable` or `maxUnavailable`? | Missing PDB; single replica for a stateless service |
| **Topology spread** | Are pods spread across zones and nodes? | All pods on the same node; draining that node causes outage |
| **Probes** | Does every container have `readinessProbe` and `livenessProbe`? Are they meaningful? | Missing readiness probe; pod receives traffic before it is ready |
| **Requests and limits** | Are CPU and memory requests set? Are limits reasonable? | Missing requests (no scheduling guarantee); CPU limit too low (throttling) |
| **Pod security** | Does the namespace have PSA `restricted` label? Do containers run as non-root? | Containers run as root; privilege escalation allowed |
| **NetworkPolicies** | Is there a default-deny policy? Are ingress/egress rules specific? | No NetworkPolicy; any pod can reach any other pod |
| **RBAC review** | Are ServiceAccounts scoped? Are ClusterRoleBindings minimal? | Deployment using `default` SA with broad RBAC |
| **TLS and DNS** | Are all external endpoints HTTPS? Is cert-manager issuing and renewing? | Self-signed certificate; no renewal automation |
| **Observability** | Are there dashboards for the four golden signals? Are there alerts for restarts, saturation and cert expiry? | No cert-expiry alert; no memory saturation alert |
| **Backups** | Are etcd snapshots scheduled? Are database dumps running? Have restores been tested? | Snapshots never tested; no DB backup CronJob |
| **Upgrade plan** | Is the current Kubernetes version within support window? Is there a node upgrade plan? | Running N-3; no upgrade documented |
| **Cost visibility** | Is OpenCost or cloud billing configured? Are requests right-sized? | No cost visibility; requests are set to maximums "to be safe" |

### 4.2 TLS and DNS automation

**cert-manager** is the standard add-on for automated certificate issuance and renewal in Kubernetes. It watches `Certificate` CRs and `Ingress`/`Gateway` annotations and communicates with ACME (Let's Encrypt) or an internal CA.

```yaml
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: brewbase-tls
  namespace: brewbase
spec:
  secretName: brewbase-tls-secret
  issuerRef:
    name: letsencrypt-prod
    kind: ClusterIssuer
  dnsNames:
  - brewbase.example.com
```

cert-manager renews the certificate automatically when it is 2/3 of the way through its validity period (default 90 days for Let's Encrypt). The renewed certificate replaces the Secret; the Gateway controller picks up the new cert without a pod restart.

**external-dns** (concept): external-dns watches Services and Gateway objects and creates DNS records in a DNS provider (Route53, Cloud DNS, Azure DNS). Combined with cert-manager, it provides fully automated TLS and DNS for new Services with zero manual DNS changes.

### 4.3 Multi-environment layout: namespaces vs clusters

| Approach | Pros | Cons |
|---|---|---|
| Namespaces (dev/staging/prod in same cluster) | Simple; cheap; fast iteration | Blast radius: a cluster failure affects all envs; resource contention |
| Separate clusters per env | Strong isolation; independent upgrade schedules; separate RBAC | Higher cost; more operational surfaces |
| Hub-and-spoke (Argo CD hub, spoke clusters) | Central GitOps management; isolation per cluster | Hub is a critical dependency |

**Recommended pattern for most teams:** separate cluster for production; namespaces for dev and staging within a shared cluster; promote through environments via GitOps with environment-specific overlays (Kustomize) or values (Helm).

**ResourceQuotas per team:**

```yaml
apiVersion: v1
kind: ResourceQuota
metadata:
  name: team-brewbase
  namespace: brewbase
spec:
  hard:
    requests.cpu: "10"
    requests.memory: 20Gi
    limits.cpu: "20"
    limits.memory: 40Gi
    pods: "50"
    services.loadbalancers: "2"
```

ResourceQuotas prevent one team from starving others in a shared cluster.

### 4.4 Observability: dashboards and alerts

The monitoring stack from C15-L26 (Prometheus, Grafana, Alertmanager) needs production alerts:

**Minimum alert set for Brewbase:**

| Alert | Expression | Severity |
|---|---|---|
| Pod restart spike | `rate(kube_pod_container_status_restarts_total[5m]) > 0.1` | Warning |
| High CPU saturation | `container_cpu_usage_seconds_total / kube_pod_container_resource_limits_cpu_cores > 0.9` | Warning |
| Memory near limit | `container_memory_working_set_bytes / kube_pod_container_resource_limits_memory_bytes > 0.85` | Warning |
| Certificate expiry < 14 days | `certmanager_certificate_expiration_timestamp_seconds - time() < 1209600` | Critical |
| Persistent volume near full | `kubelet_volume_stats_used_bytes / kubelet_volume_stats_capacity_bytes > 0.85` | Warning |
| Deployment unavailable | `kube_deployment_status_replicas_unavailable > 0` | Critical |

### 4.5 Cost visibility with OpenCost

OpenCost is an open-source, vendor-neutral cost allocation tool that attributes Kubernetes resource costs to namespaces, Deployments, and labels. It reads cloud pricing APIs (or a custom price sheet for on-prem) and applies them to observed pod resource usage.

**Key metrics:**

- **Cost per namespace**: what each team's workloads cost per day.
- **Efficiency**: ratio of average resource usage to request. A pod with `requests.cpu: 500m` that averages 50m CPU usage is 10% efficient; the other 450m is reserved but wasted.
- **Right-sizing suggestions**: OpenCost compares requests to observed usage over a time window and recommends lower requests for over-provisioned containers.

```bash
# Install OpenCost (Helm)
helm repo add opencost https://opencost.github.io/opencost-helm-chart
helm install opencost opencost/opencost -n opencost --create-namespace

# View cost by namespace
kubectl port-forward svc/opencost -n opencost 9090:9090
# Then: curl http://localhost:9090/model/allocation?window=1d&aggregate=namespace
```

### 4.6 Secure supply chain (concept; detail in C21)

Production environments should enforce image signing and digest pinning:

- **Image digests**: reference images by digest (`nginx@sha256:...`) instead of tag, preventing tag mutation attacks.
- **Signature verification**: tools like Cosign and Kyverno policies verify that container images were signed by a trusted pipeline before allowing pods to start.
- **Admission controller**: a Kyverno or OPA/Gatekeeper policy blocks unsigned or unverified images at admission time.

This lesson introduces these concepts; full implementation is covered in C21 (Supply Chain Security).

### 4.7 Writing a readiness review report

A readiness review report structures findings for an engineering lead and a business stakeholder:

```
# Brewbase Production Readiness Review
Date: 2026-11-18
Reviewer: Platform Team
Environment: brewbase-prod (kind, 3 nodes)

## Summary
N findings: X Critical, Y High, Z Medium, W Low
Go-live recommendation: [blocked / conditional / approved]

## Findings

### CRIT-01: Missing readiness probe on orders service
Risk: pods receive traffic before the application is ready, causing 502 errors during deploys.
Evidence: kubectl get deploy orders -n brewbase -o jsonpath='{.spec.template.spec.containers[0].readinessProbe}' returns null.
Fix: add readinessProbe with httpGet to /healthz; estimated effort 1 hour.
Status: open.

...

## Sign-off
Platform lead: [name]
Application lead: [name]
```

### Key terms

| Term | Definition |
|---|---|
| **PodDisruptionBudget (PDB)** | Policy that limits voluntary disruptions to a set of pods |
| **ResourceQuota** | Namespace-level cap on total resource consumption |
| **cert-manager** | Kubernetes add-on for automated certificate issuance and renewal |
| **external-dns** | Add-on that creates DNS records for Services and Gateways |
| **OpenCost** | Open-source cost allocation tool for Kubernetes |
| **right-sizing** | Reducing resource requests to match actual observed usage |
| **readiness review** | Structured assessment of a system against production-readiness criteria |
| **PSA restricted** | The strictest built-in Pod Security Admission policy |

## 5. Architecture and working principles

```mermaid
%% C15-D29 Production-style Brewbase platform on Kubernetes
flowchart TD
    GIT["GitOps repo\n(Helm charts + Kustomize overlays)"]
    ARGO["Argo CD\n(reconciles cluster)"]
    CLUSTER["kind cluster\n3 nodes"]
    NS["brewbase namespace\nPSA: restricted\nResourceQuota"]
    GW["Gateway API\n+ cert-manager TLS"]
    HPA["HPA + KEDA\n(autoscaling)"]
    NET["NetworkPolicies\ndefault-deny"]
    OBS["Prometheus + Grafana\nAlertmanager"]
    COST["OpenCost\n(cost allocation)"]
    BAK["etcd CronJob\n+ Velero"]

    GIT --> ARGO --> CLUSTER
    CLUSTER --> NS
    NS --> GW
    NS --> HPA
    NS --> NET
    CLUSTER --> OBS
    CLUSTER --> COST
    CLUSTER --> BAK
```

## 6. Real-world engineering examples

**Example 1 – PDB saves a node drain:**

During a Kubernetes node upgrade, the platform team drains `node-2`. The orders Deployment has 3 replicas and a PDB of `minAvailable: 2`. The drain evicts one pod and waits; the second eviction is blocked until a replacement pod on another node is `Ready`. Total downtime for the orders service: zero. Without the PDB, the drain would evict all pods simultaneously.

**Example 2 – cert-manager prevents an outage:**

A manually created TLS Secret expired without anyone noticing. Users see `NET::ERR_CERT_DATE_INVALID`. After migrating to cert-manager with a ClusterIssuer and a `Certificate` CR, the certificate is renewed automatically 30 days before expiry. The monitoring alert for `certificate expiry < 14 days` fires 14 days before expiry as a warning, giving the team time to investigate if automation fails.

**Example 3 – OpenCost reveals over-provisioning:**

The `brewbase` namespace has `requests.cpu: 2000m` on the web tier. OpenCost shows average usage of 120m over 7 days (6% efficiency). After right-sizing to `requests.cpu: 300m` and `limits.cpu: 1000m`, the namespace fits on half as many nodes, reducing cluster cost by 40%.

## 7. Technical demonstration

**Apply PSA restricted label to namespace:**

```bash
kubectl label namespace brewbase \
  pod-security.kubernetes.io/enforce=restricted \
  pod-security.kubernetes.io/warn=restricted \
  pod-security.kubernetes.io/audit=restricted
```

**Verify PDB coverage:**

```bash
kubectl get pdb -n brewbase
# NAME              MIN AVAILABLE   MAX UNAVAILABLE   ALLOWED DISRUPTIONS   AGE
# orders-pdb        2               N/A               1                     5m
# web-pdb           N/A             1                 2                     5m

# Find Deployments with no PDB:
kubectl get deploy -n brewbase -o name | while read d; do
  name=$(echo $d | cut -d/ -f2)
  pdb=$(kubectl get pdb -n brewbase -o jsonpath="{.items[?(@.spec.selector.matchLabels.app==\"$name\")].metadata.name}")
  [ -z "$pdb" ] && echo "No PDB: $name"
done
```

**Check resource requests and limits:**

```bash
kubectl get pods -n brewbase -o json | \
  jq -r '.items[] | .metadata.name as $p |
    .spec.containers[] |
    [$p, .name,
     (.resources.requests.cpu // "MISSING"),
     (.resources.requests.memory // "MISSING"),
     (.resources.limits.cpu // "MISSING"),
     (.resources.limits.memory // "MISSING")] | @tsv' | \
  column -t
```

**Check for pods running as root:**

```bash
kubectl get pods -n brewbase -o json | \
  jq -r '.items[] | .metadata.name as $p |
    .spec.containers[] |
    select(.securityContext.runAsNonRoot != true) |
    [$p, .name, "runAsNonRoot: NOT SET"] | @tsv'
```

**Run a full readiness script (from the lab):**

```bash
./scripts/readiness-check.sh brewbase
# [CRIT] orders: no readinessProbe
# [HIGH] web: no PDB
# [HIGH] db: running as root (UID 0)
# [MEDIUM] web: CPU request not set
# [LOW] all: no topology spread constraint
# Score: 3 Critical, 2 High, 1 Medium, 1 Low
```

## 8. Hands-on lab

**C15-LAB37: Break the cluster – the go-live review**

Bootstrap a multi-node kind cluster from a GitOps repository that includes ten seeded defects. Use the provided `readiness-check.sh` script to find them. For each defect: record the finding with evidence (the exact kubectl output), apply the fix, verify the fix passes the check, and write one sentence explaining the production risk.

Defect categories: missing probes, missing PDB, over-privileged containers, absent NetworkPolicies, missing resource requests, misconfigured HPA, expired certificate (mocked), absent etcd backup CronJob, missing Alertmanager rules, and over-provisioned requests.

**Success criteria:** `readiness-check.sh` exits 0 (all checks pass); the written report contains all ten findings with evidence and risk classification.

See [labs/LAB37_Break_The_Cluster_The_Go_Live_Review/README.md](../labs/LAB37_Break_The_Cluster_The_Go_Live_Review/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Node drain hangs indefinitely | PDB `minAvailable` equals total replicas; no room to evict | Lower `minAvailable` by 1, or scale up replicas before draining |
| Pod rejected after adding PSA restricted label | Pod runs as root or uses a privileged capability | Fix `securityContext`; set `runAsNonRoot: true`, `allowPrivilegeEscalation: false`, drop `ALL` capabilities |
| HPA oscillates (scale up then immediately down) | CPU limit too low; spikes above 100% trigger scale-up, then usage drops | Raise CPU limit or tune HPA `stabilizationWindowSeconds` |
| cert-manager certificate stuck `NotReady` | ACME DNS or HTTP challenge failing; issuer misconfigured | `kubectl describe certificaterequest -n brewbase`; check challenge pod logs |
| OpenCost shows no data | kube-state-metrics or node-exporter not running | Verify Prometheus scrapes; check `kubectl get pod -n monitoring` |
| NetworkPolicy blocks GitOps reconciliation | Argo CD agent in `argocd` namespace cannot reach pods | Add an egress rule allowing traffic from `argocd` namespace to application namespaces |
| ResourceQuota prevents pod creation | Namespace quota exhausted | `kubectl describe resourcequota -n brewbase`; raise quota or reduce requests |

## 10. Best practices

1. **Run the readiness checklist in CI before promoting to production**, not as a one-time review before go-live.
2. **Every Deployment with more than one replica needs a PDB.** `minAvailable: 1` is the minimum; prefer `minAvailable: N-1` where N is the replica count.
3. **Set `runAsNonRoot: true` and `allowPrivilegeEscalation: false` on every container.** Use PSA `restricted` enforcement on production namespaces.
4. **Never leave CPU limits unset in a shared cluster.** An unthrottled pod can starve its neighbours; use VPA recommendations to right-size limits.
5. **Alert on certificate expiry at 14 days**, not at expiry. A 24-hour window does not give time to debug an ACME challenge failure.
6. **Test PDB behaviour by draining a non-production node** before the first production drain. Some PDB configurations only reveal problems under real eviction conditions.
7. **Write readiness review findings as code** (a script or policy), not a document. Documents drift; a script re-runs on every deploy and catches regressions.
8. **Involve the application team in the readiness review.** Platform engineers find infrastructure gaps; application engineers find probe, limit, and dependency gaps.

## 11. Knowledge check

1. A Deployment has 3 replicas and `minAvailable: 3` in its PDB. A node is drained. What happens? (The drain is blocked indefinitely. No pod can be evicted because that would reduce available pods below 3. Reduce `minAvailable` to 2 or scale to 4 replicas before draining.)

2. A pod fails the PSA `restricted` check with `allowPrivilegeEscalation: true`. Where do you fix this? (In the container's `securityContext`: `allowPrivilegeEscalation: false`. Also check the pod-level securityContext.)

3. The HPA is configured with `minReplicas: 2, maxReplicas: 10, targetCPUUtilizationPercentage: 70`. CPU usage is 95% but the HPA has not scaled out. What could explain this? (The CPU limit is too low; the container is throttled at the limit, so actual CPU usage is capped and the utilisation metric never reaches 70% of the limit. Raise the limit or the request so the HPA metric reflects real load.)

4. cert-manager's certificate is renewed but the Gateway still serves the old certificate. What is the likely cause? (The Gateway controller has not reloaded the Secret. This should happen automatically; check whether the Gateway controller supports Secret watching and reload, and whether the Secret name and namespace match the Gateway's TLS configuration.)

5. OpenCost reports 8% CPU efficiency for the orders service over 7 days. The team wants to right-size. What is a safe approach? (Reduce `requests.cpu` to roughly 2–3× the observed P95 usage (not the average), not lower. The request must cover traffic spikes. Adjust over multiple deploy cycles; do not drop to the average usage in one step.)

6. A NetworkPolicy implements default-deny-all in the `brewbase` namespace. After applying it, Argo CD cannot sync the namespace. Why? (Argo CD's application controller, running in the `argocd` namespace, can no longer reach pods in `brewbase`. Add an ingress NetworkPolicy allowing traffic from the `argocd` namespace to the relevant ports.)

7. What is the difference between a readiness probe and a liveness probe, and why do both matter for production? (Readiness probe: controls whether the pod receives traffic from the Service. Liveness probe: controls whether the container is restarted when it deadlocks. A pod can be live (not restarted) but not ready (not receiving traffic). Missing readiness causes 502s during deploys; missing liveness allows deadlocked pods to accumulate.)

8. You are writing a readiness review report. How do you classify a finding? (By risk: Critical = immediate production risk (data loss, full outage); High = likely to cause an incident within weeks; Medium = operational debt that reduces reliability; Low = improvement with minimal near-term risk.)

## 12. Practical assignment

Bootstrap the LAB37 cluster from the GitOps repository. Using only `kubectl`, `helm`, `jq` and the provided `readiness-check.sh`, find and fix all ten seeded defects. For each:

- Record the finding: area, severity, evidence (command + output), fix applied, verification command and output.
- After all fixes: re-run `readiness-check.sh` and confirm it exits 0.
- Produce a final readiness report in the format from section 4.7, with all ten findings documented.
- Add a cost section: use OpenCost (or the mock data provided in the lab) to report efficiency per Deployment and propose three right-sizing actions ranked by savings.

## 13. Lesson summary

A production-ready Kubernetes environment is not just a running cluster. It requires PDBs for every multi-replica Deployment, meaningful probes on every container, correct resource requests and limits, PSA restricted enforcement, NetworkPolicies, automated TLS with cert-manager, production alerts on the four golden signals plus certificate expiry, scheduled etcd backups, and cost visibility with right-sizing. The readiness checklist structures this as a repeatable, evidence-based review. The lab grounds every checklist item in a seeded real defect that can be diagnosed with standard kubectl tooling. This lesson closes the C15 Kubernetes course: you have built a cluster, deployed workloads, configured networking, managed upgrades, operated GitOps, and now reviewed the whole system against production criteria.

## 14. Further learning

- [Production Readiness Review - Google SRE Workbook](https://sre.google/workbook/launching-simple/) (the original PRR pattern)
- [Kubernetes production best practices (Learnk8s)](https://learnk8s.io/production-best-practices)
- [cert-manager documentation](https://cert-manager.io/docs/)
- [OpenCost](https://www.opencost.io/docs/)
- [Kyverno policies for production](https://kyverno.io/policies/) (extends PSA with custom rules)
- Next course: C16 – Kubernetes in Production (DR, multi-cluster, advanced observability, cost engineering)
