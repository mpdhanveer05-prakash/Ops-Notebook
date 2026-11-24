---
id: C18-L10
title: "Troubleshooting: Brewbase cannot reach its database"
course: C18
module: C18-M2
lesson_number: 10
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 90
---

## 1. Lesson introduction

The Brewbase orders-api returns `connection refused` to PostgreSQL. The database exists. The credentials are correct. Something in the network path is broken. This lesson teaches a structured network-path diagnosis: from DNS resolution, to routing, to NSG, to private endpoint, to the database's firewall. We reproduce and fix three common Brewbase network failures.

## 2. Prerequisites

- Completed L06-L09 (VNet, subnets, NSGs, private endpoint, and load balancer configured)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Follow a structured five-step network path diagnosis
2. Use `nslookup`, `Test-NetConnection`, and Azure Network Watcher for diagnosis
3. Identify whether a connection failure is DNS, NSG, routing, or service-side
4. Fix three specific Brewbase network failures
5. Use Connection Monitor to continuously validate Brewbase connectivity

## 4. Conceptual explanation

### Five-step network path diagnosis

```
Step 1: DNS resolution — does the FQDN resolve to the expected IP?
Step 2: Routing — does the route table send traffic to the right next hop?
Step 3: NSG — does the NSG allow the traffic at source and destination?
Step 4: Private endpoint — is the endpoint healthy? Is the connection approved?
Step 5: Service-side firewall — is the service's own network rule set blocking the IP?
```

### Key tools

| Tool | What it checks |
|---|---|
| `nslookup` / `Resolve-DnsName` | DNS resolution; confirms private vs. public IP |
| `Test-NetConnection -Port 5432` | TCP reachability to the database port |
| `az network watcher test-ip-flow` | NSG evaluation for a specific traffic flow |
| `az network watcher troubleshoot` | End-to-end VPN/gateway diagnostic |
| Connection Monitor | Continuous reachability test from VM to endpoint |
| Activity Log | API calls, failed deployments |

### Common Brewbase failure sources

| Symptom | Likely cause |
|---|---|
| DNS resolves to public IP inside VNet | Private DNS zone not linked to VNet |
| TCP connect times out | NSG blocking port 5432; or no route to destination |
| TCP connect refused | Service-side firewall; private endpoint not approved |
| Intermittent drops | Health probe misconfigured; backend pool member unhealthy |

## 5. Architecture and working principles

```mermaid
flowchart TD
    App[orders-api\napp-subnet] --> DNS{DNS resolves\nto private IP?}
    DNS -- No --> FixDNS[Fix: link private DNS zone to VNet]
    DNS -- Yes --> Route{Route to\ndata-subnet?}
    Route -- Blocked by UDR --> FixRoute[Fix: adjust UDR or add route]
    Route -- OK --> NSG{NSG allows\nport 5432?}
    NSG -- Denied --> FixNSG[Fix: add NSG allow rule]
    NSG -- Allowed --> PE{Private endpoint\napproved?}
    PE -- Pending --> ApprovePE[Fix: approve private endpoint connection]
    PE -- Approved --> DB{Database firewall\nallows VNet?}
    DB -- Denied --> FixDB[Fix: add VNet rule or disable public firewall]
    DB -- Allowed --> Connected[Connected!]
```

## 6. Real-world engineering examples

**DNS split-brain:** A team deployed a PostgreSQL flexible server and created a private endpoint. The app still resolved to the public IP and failed. The issue: the private DNS zone `privatelink.postgres.database.azure.com` existed but was not linked to the spoke VNet. Adding the VNet link resolved it.

**NSG too restrictive:** An engineer set `DenyAllInbound` at priority 100 (highest priority) on `data-nsg`, intending it as a catch-all. It blocked everything before the allow rules at priority 200. NSG rules are evaluated lowest-first; the deny-all should be at 4096.

**Brewbase context:** The broken lab for this lesson has three pre-introduced faults: missing DNS zone link, NSG priority inversion, and private endpoint not approved. Students diagnose each fault using the five-step method.

## 7. Technical demonstration

```bash
# Step 1: Check DNS from inside a VM (replace with your PostgreSQL FQDN)
# nslookup brewbase-dev-pg.postgres.database.azure.com
# Expected inside VNet: 10.10.3.x (private IP)
# If public IP returned: DNS zone not linked

# Step 2: Check routing (from Network Watcher)
az network watcher show-next-hop \
  --resource-group brewbase-dev-app-rg \
  --vm brewbase-dev-app-vm01 \
  --source-ip 10.10.2.4 \
  --dest-ip 10.10.3.5

# Step 3: Check NSG flow (requires VM NIC ID)
az network watcher test-ip-flow \
  --resource-group brewbase-dev-app-rg \
  --vm brewbase-dev-app-vm01 \
  --direction Outbound --protocol TCP \
  --local 10.10.2.4:1234 --remote 10.10.3.5:5432

# Step 4: Check private endpoint state
az network private-endpoint show \
  --resource-group brewbase-dev-network-rg \
  --name brewbase-pg-pe \
  --query "privateLinkServiceConnections[].{state:privateLinkServiceConnectionState.status}" -o table

# Step 5: Check PostgreSQL firewall rules
az postgres flexible-server firewall-rule list \
  --resource-group brewbase-dev-data-rg \
  --name brewbase-dev-pg -o table

# Check NSG rules on data-nsg
az network nsg rule list \
  --resource-group brewbase-dev-network-rg \
  --nsg-name data-nsg --query "[].{name:name,priority:priority,access:access,direction:direction,destPort:destinationPortRange}" -o table
```

## 8. Hands-on lab

See [labs/LAB10_Repair_the_Brewbase_network/README.md](../labs/LAB10_Repair_the_Brewbase_network/README.md).

**Goal:** Diagnose and fix three pre-introduced network failures preventing Brewbase from connecting to its database.

**Success criteria:**
- `Test-NetConnection -ComputerName <pg-fqdn> -Port 5432` from a VM in `app-subnet` returns `TcpTestSucceeded: True`
- A `diagnosis_report.md` documents: fault, evidence, and fix for each of the three failures

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Checking from wrong VM/subnet | Test passes from wrong VM; actual app still fails | Test from a VM in the same subnet as the app |
| Waiting for NSG Flow Log data | Diagnosis attempts to interpret logs before they appear | Use `test-ip-flow` for instant NSG evaluation |
| Approving private endpoint in wrong tenant | Approval button greyed out | Use `az network private-endpoint-connection approve` from the resource owner |
| Assuming NSG is the problem | NSG allows; still no connection | Check private endpoint state and DNS resolution next |
| Forgetting data-nsg also has outbound default rules | Outbound to 10.10.3.x blocked | Add outbound allow rule if outbound default deny is in place |

## 10. Best practices

1. **Follow the five-step sequence** — skipping steps leads to false diagnoses; a DNS problem looks like an NSG problem if you skip step 1.
2. **Test from the application's exact subnet** — network policies are per-subnet; a test from a different subnet gives a different result.
3. **Enable Connection Monitor early** — set up continuous reachability tests during provisioning; failures surface before the app team notices.
4. **Document the fix, not just the symptom** — write what you changed and why; this becomes the runbook for the next incident.
5. **Keep a network topology diagram current** — after each change, update the topology; stale diagrams are worse than no diagrams.

## 11. Knowledge check

1. DNS inside a VNet resolves a service's FQDN to its public IP. The most likely cause is:
   a) NSG blocking port 53  b) Private DNS zone not linked to the VNet  c) The service has no private endpoint  d) The VNet has no internet access

2. `Test-NetConnection -Port 5432` returns `TcpTestSucceeded: False` from inside `app-subnet`. After confirming DNS is correct, the next check is:
   a) Check the storage account firewall  b) Check the NSG rules on `data-nsg`  c) Re-create the private endpoint  d) Restart the database

3. A private endpoint connection state of `Pending` means:
   a) The endpoint is being provisioned  b) The service owner has not approved the connection  c) DNS is not configured  d) The endpoint is unhealthy

4. Network Watcher `test-ip-flow` tells you:
   a) Whether DNS resolves correctly  b) Whether an NSG would allow or deny a specific traffic flow  c) Whether the service's firewall allows the traffic  d) The current routing path

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Set up an Azure Monitor Connection Monitor from a VM in `app-subnet` to the PostgreSQL private IP on port 5432. Set a check interval of 60 seconds.
2. Intentionally break the connection (add a priority-100 Deny rule to `data-nsg`) and observe how quickly Connection Monitor detects the failure.
3. Fix the break, wait for Connection Monitor to show recovery, and document the detection-to-recovery timeline.

## 13. Lesson summary

Network failures follow a predictable path: DNS → routing → NSG → private endpoint → service firewall. Following the five steps in order eliminates guesswork. Key tools: `nslookup` for DNS, `test-ip-flow` for NSG, `show-next-hop` for routing, and Connection Monitor for continuous validation. The three Brewbase failures (DNS zone not linked, NSG priority inversion, unapproved private endpoint) each have a specific fix.

## 14. Further learning

- [Azure Network Watcher overview](https://learn.microsoft.com/en-us/azure/network-watcher/network-watcher-overview)
- [Connection Monitor](https://learn.microsoft.com/en-us/azure/network-watcher/connection-monitor-overview)
- [Troubleshoot private endpoints](https://learn.microsoft.com/en-us/azure/private-link/troubleshoot-private-endpoint-connectivity)
- [NSG Flow Logs](https://learn.microsoft.com/en-us/azure/network-watcher/network-watcher-nsg-flow-logging-overview)
