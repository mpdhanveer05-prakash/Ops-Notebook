---
id: C19-L07
title: "Troubleshooting: the VPC that drops traffic"
course: C19
module: C19-M2
lesson_number: 7
status: draft
validated_on: null
level: intermediate
type: troubleshooting
estimated_minutes: 120
---

## 1. Lesson introduction

A VPC that drops traffic is one of the most time-consuming issues to diagnose in Google Cloud because the symptoms — timeouts, refused connections, 502s — look identical whether the problem is a firewall rule, a routing issue, a misconfigured load balancer, Cloud NAT not covering the right subnet, or a Cloud DNS record pointing nowhere. This lesson teaches a layered diagnosis framework: start at the data plane, isolate the layer, then confirm with Connectivity Tests and VPC Flow Logs.

## 2. Prerequisites

- C19-L05 completed: VPC networks, firewall rules, and private access
- C19-L06 completed: Cloud Load Balancing and Cloud DNS
- C19-L04 completed: systematic troubleshooting methodology

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply a layered diagnosis framework (connectivity → routing → firewall → NAT/DNS) to a network fault
2. Use Connectivity Tests to verify reachability between two endpoints without sending live traffic
3. Read VPC Flow Logs to find which firewall rule is matching or dropping traffic
4. Diagnose five distinct VPC traffic faults and apply the minimum fix for each
5. Write a network incident note documenting evidence, root cause, and prevention

## 4. Conceptual explanation

### The layered diagnosis framework

When traffic does not reach its destination, work from the outside in:

```
1. Is the endpoint reachable at all?       → ping / curl / nmap from outside
2. Is the routing correct?                 → gcloud compute routes list
3. Does a firewall rule allow it?          → gcloud compute firewall-rules list (check priority)
4. Is Cloud NAT covering this subnet?      → check NAT configuration scope
5. Is DNS resolving to the right address?  → dig / nslookup, compare to actual IP
6. Is the load balancer healthy?           → check backend health in Console
```

Stop as soon as you isolate the layer — do not change three things at once.

### Connectivity Tests

**Connectivity Tests** (Network Intelligence Center) simulate the data-plane path between two endpoints and report whether traffic would be allowed or dropped, and at which network element. It does not send real packets — it analyses the network configuration.

```bash
gcloud network-connectivity locations list   # check NIC availability in your region

gcloud network-management connectivity-tests create test-web-to-app \
  --source-ip-address=10.0.1.5 \
  --destination-ip-address=10.0.2.10 \
  --destination-port=8080 \
  --protocol=TCP \
  --project="$PROJECT"

gcloud network-management connectivity-tests describe test-web-to-app \
  --project="$PROJECT" \
  --format="value(latestSuccessfulProbeResult.result)"
```

Output: `REACHABLE`, `UNREACHABLE` with the specific blocking element, or `AMBIGUOUS` when the analysis is inconclusive.

### VPC Flow Logs

**VPC Flow Logs** record a sample of network flows (5-tuple: src IP, dst IP, src port, dst port, protocol) for each VM subnet. They show:

- Whether traffic was delivered or dropped
- Which firewall rule matched (the `reporter` field shows `SRC` or `DEST`)
- Bytes and packets per flow

Logs are written to Cloud Logging. Enable them on the subnet:

```bash
gcloud compute networks subnets update app-subnet \
  --region=us-central1 \
  --enable-flow-logs \
  --logging-aggregation-interval=interval-5-sec \
  --logging-flow-sampling=0.5 \
  --logging-metadata=include-all \
  --project="$PROJECT"
```

**Cost note:** Flow logs generate significant log volume on busy subnets. Disable after debugging or apply log exclusions. Sampling at 0.5 (50%) halves the volume without losing visibility.

### Five common VPC traffic faults

| Fault | Symptom | Root cause |
|---|---|---|
| **Firewall rule missing** | `Connection refused` or timeout; Connectivity Test → UNREACHABLE at firewall | Required ingress/egress rule absent |
| **Priority conflict** | Traffic blocked despite a correct allow rule | A lower-priority (higher number) allow rule overridden by a higher-priority (lower number) deny rule |
| **Cloud NAT scope gap** | Outbound internet traffic fails from one subnet | Cloud NAT configured for `--nat-custom-subnet-ip-ranges` that excludes a subnet |
| **DNS pointing to wrong IP** | App resolves but cannot connect; curl shows connection refused | A record updated to wrong IP after a VM restart |
| **Health check firewall missing** | LB reports all backends `UNHEALTHY`; 502 from LB | Health check source ranges not in firewall rule |

## 5. Architecture and working principles

```mermaid
%% Layered VPC diagnosis flowchart
flowchart TD
    FAULT[Traffic not reaching destination] --> CONN[Run Connectivity Test\nor curl from VM inside VPC]
    CONN -->|UNREACHABLE: firewall| FW[Check firewall rules:\ngcloud compute firewall-rules list\nFix: add missing rule or fix priority]
    CONN -->|UNREACHABLE: route| RT[Check routes:\ngcloud compute routes list\nCheck Cloud NAT scope]
    CONN -->|REACHABLE but app fails| DNS[Check DNS:\ndig inside VM\nCompare to actual IP]
    DNS -->|Resolves correctly| APP[App-level problem:\ncheck port, process, TLS]
    DNS -->|Wrong IP| DNSFIX[Fix A record or\nprivate zone record]
    FW -->|Fixed| VERIFY[Re-run Connectivity Test\nConfirm REACHABLE]
    RT -->|Fixed| VERIFY

    style FAULT fill:#ea4335,color:#fff
    style VERIFY fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The firewall priority trap:** A security team applied a blanket deny rule with priority 900 to block all intra-VPC traffic except explicitly allowed patterns. A developer then added a service-to-service allow rule at priority 1000. Traffic was still blocked — the deny at 900 evaluated first. The fix was to give the allow rule a priority lower than 900 (e.g. 800) so it evaluated before the deny. Priority numbers are counterintuitive: lower number = higher priority.

**The Cloud NAT scope regression:** A platform team initially configured Cloud NAT with `--nat-all-subnet-ip-ranges` to cover all subnets. During a refactor they recreated the NAT gateway with specific subnet names for each environment, but missed the `analytics-subnet`. Analytics workers could no longer reach the external data APIs they polled. VPC Flow Logs showed outbound flows from `analytics-subnet` going to the Cloud Router but returning nothing — the NAT had no mapping for that subnet.

**The DNS stale record failure:** A Cloud SQL instance was recreated after an incident, and its private IP changed from `10.0.3.5` to `10.0.3.12`. The private Cloud DNS zone still had an A record pointing to `10.0.3.5`. Application servers resolved `db.brewbase.internal` correctly but got connection refused because nothing was listening on the old IP. Connectivity Tests showed REACHABLE to `10.0.3.5` — which is correct (firewall allows it) but the host was gone. `dig` from inside the app VM exposed the stale record.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)
REGION=us-central1

# --- Enable VPC Flow Logs on a subnet ---
gcloud compute networks subnets update app-subnet \
  --region="$REGION" \
  --enable-flow-logs \
  --logging-aggregation-interval=interval-5-sec \
  --logging-flow-sampling=0.5 \
  --logging-metadata=include-all \
  --project="$PROJECT"

# --- Run a Connectivity Test ---
# Replace SRC/DST with real IPs from your VMs
gcloud network-management connectivity-tests create ct-app-to-db \
  --source-ip-address=10.0.2.5 \
  --source-network="projects/$PROJECT/global/networks/brewbase-vpc" \
  --destination-ip-address=10.0.3.5 \
  --destination-port=5432 \
  --protocol=TCP \
  --project="$PROJECT"

# Wait a few seconds for the test to complete, then describe
gcloud network-management connectivity-tests describe ct-app-to-db \
  --format="json(latestSuccessfulProbeResult)" \
  --project="$PROJECT"

# --- Query VPC Flow Logs for dropped traffic ---
gcloud logging read \
  "resource.type=\"gce_subnetwork\"
   jsonPayload.reporter=\"DEST\"
   jsonPayload.connection.dest_port=5432
   jsonPayload.rtt_msec>0" \
  --freshness=10m \
  --format="table(timestamp,jsonPayload.connection.src_ip,jsonPayload.connection.dest_ip,jsonPayload.bytes_sent,jsonPayload.firewall_rule.name)" \
  --project="$PROJECT"

# --- Diagnose firewall rules by priority ---
gcloud compute firewall-rules list \
  --filter="network=brewbase-vpc" \
  --format="table(name,direction,priority,action,sourceRanges.list():label=SRC,targetServiceAccounts.list():label=TARGET,allowed[].map().firewall_rule():label=ALLOW,denied[].map().firewall_rule():label=DENY)" \
  --sort-by=priority \
  --project="$PROJECT"

# --- Check Cloud NAT scope ---
gcloud compute routers nats describe brewbase-nat \
  --router=brewbase-router \
  --region="$REGION" \
  --format="yaml(natIpAllocateOption,sourceSubnetworkIpRangesToNat,subnetworks)" \
  --project="$PROJECT"

# --- Verify DNS from inside a VM (via IAP) ---
gcloud compute ssh brewbase-app-vm \
  --zone="$REGION-a" \
  --tunnel-through-iap \
  --project="$PROJECT" \
  -- "dig db.brewbase.internal && dig @169.254.169.254 db.brewbase.internal"

# --- Check firewall rule for health check source ranges ---
gcloud compute firewall-rules list \
  --filter="network=brewbase-vpc sourceRanges=35.191.0.0/16" \
  --project="$PROJECT"

# --- Cleanup test resources ---
# gcloud network-management connectivity-tests delete ct-app-to-db --quiet
# gcloud compute networks subnets update app-subnet --region="$REGION" --no-enable-flow-logs
```

## 8. Hands-on lab

See [labs/LAB07_Fixing_a_Brewbase_network_that_drops_traffic/README.md](../labs/LAB07_Fixing_a_Brewbase_network_that_drops_traffic/README.md).

**Goal:** A setup script creates five network faults in `brewbase-vpc`: a missing firewall rule, a priority conflict, a Cloud NAT scope gap, a stale DNS record, and a missing health-check firewall rule. From five failing connectivity checks, the learner diagnoses and fixes each fault using Connectivity Tests, VPC Flow Logs, and gcloud.

**Success criteria:**
- All five Connectivity Tests return `REACHABLE` after fixes
- VPC Flow Logs show no `DENY` entries for the fixed flows
- Load balancer backends return `HEALTHY` after the health-check rule is added
- Incident note documents each fault: symptom, evidence, root cause, minimum fix, prevention

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Firewall priority confusion | Allow rule exists but traffic is blocked | Print rules sorted by priority: lower number = higher priority, evaluated first |
| Fixing too many things at once | Cannot tell which fix worked | Change one thing, re-run Connectivity Test, then proceed |
| VPC Flow Logs not enabled | No log entries for investigation | Enable on the specific subnet; wait 1-2 minutes for logs to appear |
| Testing from outside the VPC | Connectivity Test results do not match in-VPC behavior | Run `curl` or `dig` from inside a VM via IAP SSH |
| Connectivity Test source not in VPC | Test returns UNDETERMINED | Specify `--source-network` matching the actual network |
| Cloud NAT not applying | Outbound traffic fails | Verify `sourceSubnetworkIpRangesToNat`; switch to `ALL_SUBNETWORKS_ALL_IP_RANGES` if unsure |

## 10. Best practices

1. **Enable VPC Flow Logs on subnets that carry regulated or business-critical traffic** — the operational visibility is worth the cost for production workloads; use sampling to control volume.
2. **Sort firewall rules by priority and audit for conflicts weekly** — a CI check that lints firewall rules catches priority conflicts before they reach production.
3. **Use Connectivity Tests in deployment pipelines** — run them against newly provisioned VMs before marking a deployment healthy; they catch firewall gaps that only appear after a network change.
4. **Automate NAT scope validation** — when you create a Cloud NAT gateway, write a test that lists all subnets in the VPC and verifies each one is covered.
5. **Keep Cloud DNS records in a version-controlled format** — Terraform or `gcloud dns record-sets import` from a YAML file. Manual records rot and become stale.
6. **Write an incident note for every network fix** — network state is invisible; without documentation, the same misconfiguration re-appears six months later.

## 11. Knowledge check

1. VPC Flow Logs record:
   a) Real-time firewall rule evaluations
   b) A sample of network flows including source IP, destination IP, ports, and whether traffic was allowed or dropped
   c) Cloud DNS query logs
   d) Cloud NAT mapping information

2. A Connectivity Test in Google Cloud:
   a) Sends real ICMP packets to verify reachability
   b) Analyses network configuration to determine if traffic would be allowed or dropped, without sending real traffic
   c) Requires both VMs to be running
   d) Can only test connectivity between VMs in the same zone

3. If a firewall allow rule at priority 1000 and a deny rule at priority 900 both match the same traffic:
   a) The allow rule wins (last write wins)
   b) The deny rule wins (lower number = higher priority = evaluated first)
   c) Both are applied; the most specific wins
   d) The rule attached to the most specific target wins

4. When Cloud NAT is configured with `--nat-custom-subnet-ip-ranges` for `subnet-a` only:
   a) All subnets in the VPC have outbound internet access
   b) Only `subnet-a` VMs can reach the internet outbound
   c) Cloud NAT provides inbound access only
   d) The configuration is invalid; NAT must cover all subnets

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Enable VPC Flow Logs on `app-subnet`, generate traffic between two VMs, and query the logs to show which firewall rule matched each flow. Write the gcloud logging filter as a reusable shell function.
2. Create a Connectivity Test from a web-tier VM to a Cloud SQL instance on port 5432. Run it, record the result, then delete an ingress firewall rule and re-run the test to verify it now shows `UNREACHABLE`.
3. Write a shell script `validate-network.sh` that runs Connectivity Tests for the five critical paths in Brewbase (web→app, app→db, app→Cloud Storage via PGA, any VM→internet via NAT, LB health check→web) and exits non-zero if any test returns `UNREACHABLE`.

## 13. Lesson summary

VPC traffic faults require a layered approach: start by confirming whether the endpoint is reachable, then isolate the layer — firewall priority, missing rule, NAT scope gap, stale DNS record, or health check source range. Connectivity Tests analyse network configuration without sending live traffic and report the specific blocking element. VPC Flow Logs record sampled flows with the matching firewall rule; enable them on critical subnets and query with the Cloud Logging filter API. The five most common VPC faults are: missing firewall rule, priority conflict, Cloud NAT scope gap, stale DNS record, and missing health-check range. Fix one thing at a time, re-verify after each change, and document every fix with an incident note.

## 14. Further learning

- [Network Intelligence Center: Connectivity Tests](https://cloud.google.com/network-intelligence-center/docs/connectivity-tests/concepts/overview) — test types and analysis
- [VPC Flow Logs](https://cloud.google.com/vpc/docs/flow-logs) — configuration, fields, and sampling
- [Firewall Rules Logging](https://cloud.google.com/vpc/docs/firewall-rules-logging) — per-rule logging alternative to Flow Logs
- [Troubleshooting VPC networking](https://cloud.google.com/vpc/docs/troubleshooting) — systematic checklist from Google
- [Cloud NAT logging](https://cloud.google.com/nat/docs/monitoring) — NAT allocation failures and translation logs
