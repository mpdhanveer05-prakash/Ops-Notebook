---
id: C21-L26
title: "Runtime threat detection with Falco"
course: C21
module: C21-M8
lesson_number: 26
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Static analysis and admission control prevent known-bad configurations from reaching the cluster. Runtime security detects actual attacks: a container spawning a shell, a process writing to `/etc/passwd`, a container reading cloud metadata. Falco instruments the kernel using eBPF and matches syscall streams against a rules engine. This lesson installs Falco on Brewbase's kind cluster, writes rules for real attack patterns, routes alerts with Falcosidekick, and simulates the detection of a crypto-miner and a credential theft attempt.

## 2. Prerequisites

- C21-L11: Container image security in depth
- C21-L19: Admission control with OPA Gatekeeper

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Install Falco with eBPF driver and explain the detection architecture
2. Write Falco rules using macros and lists for Brewbase-specific detections
3. Route alerts to multiple outputs using Falcosidekick
4. Simulate and confirm detection of a crypto-miner and a secret exfiltration attempt

## 4. Conceptual explanation

### How Falco works

Falco attaches to the Linux kernel syscall stream using an eBPF probe. Every syscall (file open, process exec, network connection) is captured and passed to the rules engine. The rules engine matches events against rules; a matching event generates an alert.

```
Kernel syscalls
  → eBPF probe (kernel driver) or kernel module
    → Falco rules engine
      → Alert output (stdout, file, gRPC, Falcosidekick)
```

**Driver options:**
- **eBPF (modern kernel probe)** — preferred; runs in user space via eBPF; requires kernel 4.14+; no kernel module needed
- **kernel module** — the original driver; requires module insertion; not supported on some managed Kubernetes nodes
- **modern eBPF** — CO-RE (Compile Once, Run Everywhere); no headers needed; requires kernel 5.8+

### Rules, macros, and lists

```yaml
# A Falco rule has four required fields:
# rule: a unique name
# condition: a filtering expression
# output: the alert message format
# priority: DEBUG, INFORMATIONAL, NOTICE, WARNING, ERROR, CRITICAL, ALERT, EMERGENCY

# Example: detect a shell spawned in a container
- rule: Terminal Shell in Container
  desc: A shell was started in a container
  condition: >
    evt.type = execve
    and evt.dir = <
    and container.id != host
    and proc.name in (shell_binaries)
  output: >
    Shell spawned in container
    (user=%user.name container=%container.name
     image=%container.image.repository proc=%proc.name
     parent=%proc.pname)
  priority: WARNING
  tags: [container, shell]

# A list is a named set of values
- list: shell_binaries
  items: [bash, sh, zsh, dash, ash, fish, ksh]

# A macro is a reusable condition snippet
- macro: container
  condition: container.id != host

- macro: spawned_process
  condition: evt.type = execve and evt.dir = <
```

### Falco default rules

Falco ships with a default ruleset covering common attack patterns. Key default rules:

| Rule | What it detects |
|---|---|
| `Terminal Shell in Container` | Interactive shell in container |
| `Sensitive file opened for reading` | Access to `/etc/shadow`, `/etc/passwd` |
| `Write below etc` | Write to `/etc/*` |
| `Outbound Connection to C2 Server` | Known C2 IP/domain connection |
| `Container Run as Root` | Container running as UID 0 |
| `Modify binary dirs` | Write to `/bin`, `/sbin`, `/usr/bin` |
| `Read AWS metadata endpoint` | Cloud metadata endpoint access `169.254.169.254` |

### Writing custom rules for Brewbase

```yaml
# Brewbase-specific rules
- rule: Brewbase orders-api unexpected outbound connection
  desc: orders-api made an unexpected outbound connection (expected: db only)
  condition: >
    outbound
    and container.image.repository contains "brewbase-orders-api"
    and not (fd.sip = "10.0.0.0/8" or fd.sport in (5432, 443))
  output: >
    orders-api unexpected outbound connection
    (ip=%fd.rip port=%fd.rport proc=%proc.name)
  priority: WARNING

- rule: Brewbase container reading secrets volume
  desc: A process other than the app read the mounted secrets volume
  condition: >
    open_read
    and container.image.repository contains "brewbase"
    and fd.name startswith "/var/run/secrets"
    and not proc.name in (node, python, java, orders-api)
  output: >
    Unexpected process reading secrets volume
    (proc=%proc.name file=%fd.name container=%container.name)
  priority: ERROR

- rule: Brewbase crypto-miner detected
  desc: A process name or cmdline matching known crypto-miner patterns
  condition: >
    spawned_process
    and container
    and (proc.name in (crypto_miner_binaries)
         or proc.cmdline contains "stratum+tcp"
         or proc.cmdline contains "--mining-threads")
  output: >
    Crypto miner detected
    (proc=%proc.name cmdline=%proc.cmdline container=%container.name
     image=%container.image.repository)
  priority: CRITICAL

- list: crypto_miner_binaries
  items: [xmrig, minerd, minergate, cgminer, bfgminer, cpuminer]
```

### Falcosidekick

Falcosidekick is a fan-out routing service for Falco alerts. It receives alerts from Falco's gRPC output and forwards them to 50+ destinations: Slack, PagerDuty, Elasticsearch, Loki, SIEM, webhooks.

```yaml
# Falcosidekick configuration
customfields:
  environment: production
  cluster: brewbase-k8s

slack:
  webhookurl: "https://hooks.slack.com/services/..."
  minimumpriority: WARNING

pagerduty:
  routingkey: "..."
  minimumpriority: CRITICAL

elasticsearch:
  hostport: "http://elasticsearch:9200"
  index: "falco"
  minimumpriority: DEBUG
```

## 5. Architecture and working principles

```mermaid
graph TD
    KERNEL[Linux kernel\nsyscall stream]
    EBPF[eBPF probe\nkernelspace capture]
    FALCO[Falco rules engine\nevent matching]
    SIDEKICK[Falcosidekick\nfan-out routing]
    SLACK[Slack]
    LOKI[Grafana Loki\nlog aggregation]
    PD[PagerDuty\non-call alert]

    KERNEL --> EBPF --> FALCO
    FALCO -->|gRPC alert| SIDEKICK
    SIDEKICK --> SLACK
    SIDEKICK --> LOKI
    SIDEKICK --> PD

    style FALCO fill:#1565c0,color:#fff
    style SIDEKICK fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The crypto-miner that persisted for 11 days:** A team deployed a web application with an RCE vulnerability. An attacker exploited it to run XMRig inside the container. The team had no runtime detection. The miner ran for 11 days before a cloud cost anomaly triggered an investigation. Post-incident: Falco deployed with the crypto-miner rule; CPU usage alerting; network egress monitoring.

**The shell that betrayed the intruder:** An attacker gained access to a production pod through a misconfigured API. They opened an interactive bash shell (`/bin/bash`) to explore the environment. Falco's `Terminal Shell in Container` rule fired within milliseconds: "Shell spawned in container (user=root container=orders-api image=gcr.io/brewbase/orders-api proc=bash)." The on-call engineer received a PagerDuty alert and initiated incident response within 3 minutes.

**The metadata endpoint access:** A supply-chain attack injected code into a dependency that called the AWS EC2 metadata endpoint (`169.254.254.254/latest/meta-data/iam/security-credentials/`) to steal the node's IAM role credentials. Falco's `Read AWS metadata endpoint` rule detected the network connection. The team blocked the exfiltration before the credentials were used. Post-incident: IMDSv2 enforced (requires a PUT request with a session token, blocking cross-container metadata access); Falco alert forwarded to SIEM.

## 7. Technical demonstration

```bash
# Install Falco with Helm
helm repo add falcosecurity https://falcosecurity.github.io/charts
helm repo update

helm install falco falcosecurity/falco \
  --namespace falco \
  --create-namespace \
  --set driver.kind=modern_ebpf \
  --set collectors.kubernetes.enabled=true \
  --set falcosidekick.enabled=true \
  --set falcosidekick.webui.enabled=true

# Wait for Falco to be ready
kubectl rollout status daemonset falco -n falco

# Check Falco is running
kubectl logs -n falco -l app.kubernetes.io/name=falco --tail=20
# → Falco initialized. Ready to detect syscall activity

# --- Simulate an attack: spawn a shell ---
kubectl run test-attack --image=ubuntu -n brewbase-production \
  --restart=Never -- sleep 3600

kubectl exec test-attack -n brewbase-production -- /bin/bash -c "id; whoami"
# Falco alert fires within ~1 second

# Check Falco alert output
kubectl logs -n falco -l app.kubernetes.io/name=falco --tail=5
# → {"output": "Warning Terminal shell in container (user=root k8s.ns=brewbase-production
#    k8s.pod=test-attack container=test-attack image=ubuntu proc=bash)", ...}

# --- Simulate: sensitive file read ---
kubectl exec test-attack -n brewbase-production -- cat /etc/shadow
# → Falco alert: Sensitive file opened for reading (file=/etc/shadow)

# --- Deploy custom Brewbase rules ---
kubectl create configmap brewbase-falco-rules \
  --from-file=brewbase_rules.yaml=labs/LAB26_falco/brewbase_rules.yaml \
  -n falco

# Update Falco to load custom rules
helm upgrade falco falcosecurity/falco \
  --namespace falco \
  --set driver.kind=modern_ebpf \
  --set collectors.kubernetes.enabled=true \
  --set falcosidekick.enabled=true \
  --set "falco.rulesFile[0]=/etc/falco/falco_rules.yaml" \
  --set "falco.rulesFile[1]=/etc/falco/k8s_audit_rules.yaml" \
  --set-json 'falco.rules=[{"path": "/etc/falco/custom-rules/brewbase_rules.yaml"}]' \
  --set-json 'falco.extraVolumeMounts=[{"name": "brewbase-rules","mountPath": "/etc/falco/custom-rules"}]' \
  --set-json 'falco.extraVolumes=[{"name": "brewbase-rules","configMap": {"name": "brewbase-falco-rules"}}]'

# --- Simulate: crypto-miner detection ---
kubectl exec test-attack -n brewbase-production -- \
  bash -c "echo 'xmrig --mining-threads 4' | bash" 2>&1 || true
# → Falco alert: Crypto miner detected (cmdline=xmrig --mining-threads 4 container=test-attack)

# --- Check Falcosidekick UI ---
kubectl port-forward -n falco svc/falco-falcosidekick-ui 2802:2802
# → Open http://localhost:2802 to see all alerts with priority, container, namespace

# --- Clean up attack pod ---
kubectl delete pod test-attack -n brewbase-production
```

## 8. Hands-on lab

See [labs/LAB26_falco/README.md](../labs/LAB26_falco/README.md).

**Goal:** Install Falco with the modern eBPF driver on kind, write three custom rules for Brewbase (unexpected outbound connection, secrets volume access, crypto-miner), simulate each attack from a pod, verify Falco detects and alerts on all three, route alerts via Falcosidekick.

**Success criteria:**
- Falco running with modern eBPF; default rules active
- Custom Brewbase rules loaded; all three test attacks detected
- Falcosidekick routing alerts to at least one output (stdout + webhook)
- Falcosidekick UI shows alert history with correct severity and container metadata

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Wrong driver for Kubernetes node | Falco pod stuck in `Init:0/1` | Use `modern_ebpf` for kind; check kernel version (`uname -r`) |
| Custom rules file not loaded | Custom rules not firing | Check the `falco.rulesFile` Helm value includes the custom rules path |
| Falco alert noise from system processes | Too many false positives | Add `and not proc.name in (...)` exceptions to rules; tune gradually |

## 10. Best practices

1. **Use `modern_ebpf` on supported kernels** — no kernel module insertion required; better compatibility with managed Kubernetes.
2. **Start with the default ruleset before adding custom rules** — understand what fires by default before tuning.
3. **Use Falcosidekick for all alert routing** — Falco's built-in stdout output is not suitable for production alerting.
4. **Add container and Kubernetes context to alerts** — Falco's `%container.name`, `%k8s.ns.name`, `%k8s.pod.name` fields are essential for incident response.
5. **Tune rules to reduce noise before enforcing** — a noisy Falco installation leads to alert fatigue; tune `condition` expressions and exception lists incrementally.

## 11. Knowledge check

1. Falco detects threats by:
   a) Scanning container images for vulnerabilities at runtime
   b) Instrumenting the Linux kernel syscall stream with an eBPF probe and matching events against a rules engine
   c) Reading Kubernetes audit logs and correlating events
   d) Analysing network traffic between pods with a service mesh proxy

2. A Falco macro is:
   a) A set of values referenced in a rule condition (like a constant list)
   b) A reusable named condition fragment that can be referenced in multiple rules
   c) A named rule that runs automatically on a schedule
   d) An output template for formatting alert messages

3. Falcosidekick is used to:
   a) Extend Falco's rule engine with JavaScript
   b) Fan out Falco alerts to multiple destinations (Slack, PagerDuty, Elasticsearch) via a single gRPC connection from Falco
   c) Store Falco rules in an OCI registry for distribution
   d) Provide a web UI for editing Falco rules in real-time

4. The `modern_ebpf` driver differs from the kernel module driver in that:
   a) It is slower but requires no kernel privileges
   b) It uses CO-RE (Compile Once, Run Everywhere) and runs as an eBPF program without requiring kernel module insertion; requires kernel 5.8+
   c) It only monitors network syscalls, not file and process events
   d) It runs in a sidecar container inside each monitored pod

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a Falco rule that detects when a Brewbase pod reads from the mounted ServiceAccount token file (`/var/run/secrets/kubernetes.io/serviceaccount/token`). Why is this significant? When would this be a legitimate access and when would it indicate an attack? Add the appropriate exceptions.
2. Research the Falco talon/respond project (or Falco Response Executor). How can you automate a response to a Falco alert — for example, quarantining a compromised pod by adding a network policy or labelling it for eviction? Implement a simple response: when Falco fires `Terminal Shell in Container` for a Brewbase pod, automatically label that pod with `quarantine: "true"` via a webhook.
3. Analyse the signal-to-noise ratio of Falco's default rules against a Brewbase workload. Run Falco for 30 minutes with default rules against a live kind cluster with Brewbase deployed. Count the alerts. Categorize them as: true positives (actual risk), false positives (noise), or unknowns. Propose rule tuning for the top-5 false positives.

## 13. Lesson summary

Falco detects actual attacks at runtime by instrumenting the Linux kernel syscall stream with eBPF. Rules define conditions (filtered syscall expressions), priorities, and output templates. Macros and lists reduce repetition. Falcosidekick fans out alerts to Slack, PagerDuty, Elasticsearch, and others. Write custom rules for Brewbase-specific patterns: unexpected outbound connections, secrets volume access, and crypto-miner process names. Tune rules to reduce noise before enforcing; always include container and Kubernetes metadata in alert output for incident response efficiency.

## 14. Further learning

- [Falco documentation](https://falco.org/docs/) — rules, drivers, configuration
- [Falcosidekick](https://github.com/falcosecurity/falcosidekick) — alert routing reference
- [Falco rules repository](https://github.com/falcosecurity/rules) — default and community rules
- [CNCF Falco project](https://www.cncf.io/projects/falco/) — project status and security audit
- [eBPF and Falco](https://falco.org/blog/choosing-a-driver/) — driver selection guide
