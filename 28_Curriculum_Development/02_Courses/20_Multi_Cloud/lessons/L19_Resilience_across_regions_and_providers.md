---
id: C20-L19
title: "Resilience across regions and providers"
course: C20
module: C20-M7
lesson_number: 19
status: draft
validated_on: null
level: specialist
type: concept
estimated_minutes: 120
---

## 1. Lesson introduction

The intuition that "two clouds means more resilient" is partly right and mostly incomplete. Multi-provider resilience protects against one class of failures — a provider-wide or regional outage — while doing nothing about the correlated failures that actually caused most of the high-profile multi-cloud outages: shared DNS, shared identity providers, shared CDNs, and third-party dependencies that both clouds share. This lesson maps the failure domain landscape honestly and matches DR strategies to stated RTO and RPO.

## 2. Prerequisites

- C20-L02: Architecture patterns and ADRs
- C16-L22: Disaster recovery patterns (RPO, RTO, DR strategies)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare multi-zone, multi-region and multi-provider resilience on cost, complexity and coverage
2. Select a DR strategy (backup and restore, pilot light, warm standby, active-active) that meets stated RTO and RPO
3. Identify hidden shared dependencies that defeat a multi-provider design
4. Explain data replication and consistency choices across providers

## 4. Conceptual explanation

### Failure domains

| Failure domain | What it covers | What it misses |
|---|---|---|
| **Multi-zone** (within one region) | Single AZ hardware failures, power failures | Regional failures, control-plane outages, software bugs deployed across all AZs simultaneously |
| **Multi-region** (within one provider) | Regional failures, some control-plane failures | Provider-wide control-plane failures, provider-wide identity outages |
| **Multi-provider** | Full provider outage | Correlated dependencies: DNS resolvers, CDN providers, identity federation, third-party services |

**Key insight:** Most real "cloud outages" that affected multiple providers simultaneously were caused by:
- Shared DNS resolver failures (e.g., a large DNS resolver failing globally)
- Shared Anycast network dependencies
- Identity/authentication services shared between providers (e.g., Okta, PingIdentity)
- Application dependencies (Stripe, SendGrid, Twilio) that are single-provider

A multi-provider architecture with a shared identity provider is not more resilient than single-cloud for the class of failures caused by identity provider outages.

### DR strategy selection

| Strategy | RTO | RPO | Cost (vs production) | Use case |
|---|---|---|---|---|
| **Backup and restore** | Hours | Hours | Very low (storage only) | Non-critical workloads, long recovery windows acceptable |
| **Pilot light** | 20–60 min | Minutes | Low (data infra running; compute off) | Medium criticality; some automation to scale up |
| **Warm standby** | Minutes | Seconds | Medium (scaled-down running copy) | High criticality; near-zero RPO needed |
| **Active-active** | Seconds | Near-zero | High (full duplicate) | Mission-critical; zero downtime requirement |

**How to choose:**
1. State RTO and RPO from business requirements, not from technical preference
2. Match the DR strategy to the stated requirements
3. Test the strategy — an untested DR plan is a hypothesis, not a guarantee
4. Active-active is not automatically better — it costs 2–3× more and introduces consistency complexity

### Hidden shared dependencies

Before claiming multi-provider resilience, audit for shared dependencies:

| Dependency type | Example | Risk |
|---|---|---|
| **Identity provider** | Okta, PingIdentity, Azure Entra ID used by both clouds | IdP outage = no logins to either cloud |
| **DNS resolver** | A third-party DNS resolver used by workloads in both clouds | Resolver outage = name resolution fails everywhere |
| **CDN** | Cloudflare fronting both cloud deployments | CDN outage = both clouds unreachable from internet |
| **Certificate authority** | Let's Encrypt rate limit or outage | TLS cert issuance fails; services without auto-renewal go unserved |
| **Third-party API** | Stripe, SendGrid, Twilio | Third-party outage = feature unavailable regardless of which cloud is active |
| **Source control / CI/CD** | GitHub Actions used to deploy to both clouds | GitHub outage = deployments blocked; existing workloads unaffected but no new deploys |
| **Monitoring / alerting** | PagerDuty, Datadog | Monitoring outage = alert silence during an incident |

**Static stability rule:** A multi-provider system must be able to run for at least 24 hours without any requests to its control planes or dependencies. If the system requires a call to an identity provider to start, it is not statically stable.

### Data replication and consistency

| Approach | RPO | Consistency | Complexity |
|---|---|---|---|
| **Asynchronous replication** | Seconds to minutes | Eventual | Low — built into most databases |
| **Synchronous replication** | Near-zero | Strong | High — adds latency proportional to inter-provider RTT |
| **Active-active with conflict resolution** | Near-zero | Eventual with conflicts | Very high — application must handle conflict resolution |

For most Brewbase use cases: asynchronous replication is sufficient. The RPO of "minutes" means up to a few minutes of orders data is at risk during a failover. For financial transactions, synchronous replication or a sacrifice of some active-active flexibility is required.

## 5. Architecture and working principles

```mermaid
graph TD
    subgraph "What multi-provider protects against"
        P1[AWS region outage]
        P2[GCP region outage]
        P3[One provider's control plane outage]
    end

    subgraph "What multi-provider does NOT protect against"
        N1[Shared identity provider outage\ne.g. Okta]
        N2[Shared DNS resolver outage]
        N3[Third-party API outage\ne.g. Stripe, SendGrid]
        N4[Software bug deployed to both providers\ne.g. same container image]
        N5[CDN protecting both providers]
    end

    style P1 fill:#34a853,color:#fff
    style P2 fill:#34a853,color:#fff
    style P3 fill:#34a853,color:#fff
    style N1 fill:#ea4335,color:#fff
    style N2 fill:#ea4335,color:#fff
    style N3 fill:#ea4335,color:#fff
    style N4 fill:#ea4335,color:#fff
    style N5 fill:#ea4335,color:#fff
```

## 6. Real-world engineering examples

**The Okta outage that affected both clouds:** A fintech startup built multi-cloud resilience across AWS and GCP. Their engineers could log into neither cloud's console during a 90-minute Okta outage in 2023 — both clouds used Okta for workforce federation. Automated workloads continued (they used workload identity federation, which does not need Okta for token exchange), but human operations were blocked. The startup had not identified Okta as a shared dependency. Post-incident: break-glass IAM accounts (not federated) in both cloud consoles, and one-time-password backup codes stored offline.

**The warm standby that wasn't warm:** A retailer had a GCP warm standby for their AWS primary. The warm standby ran the web tier and the database, but not the message queue or the cache layer. During an AWS failover test, the GCP environment could not process orders because the queue service (AWS SQS, not replicated) had no equivalent running. The warm standby turned into a "cold standby" for orders, even though the web tier appeared healthy. Post-incident: the DR definition was expanded to include all services required for end-to-end order processing, not just the web tier.

**The RPO that wasn't tested:** A logistics company had a database replication setup from AWS to GCP with "RPO < 5 minutes" as the stated target. During an actual failover test, the database replication lag was 23 minutes because a large batch job had queued up thousands of WAL segments that had not yet been shipped. The replication target had not been verified under load. Post-incident: RPO is now measured continuously with a Prometheus metric (`pg_replication_lag_seconds`), and an alert fires at 2 minutes to trigger investigation before the RPO target is breached.

## 7. Technical demonstration

This lesson is primarily conceptual. The technical work is in L20 (health-checked DNS failover). The following is a dependency audit checklist in code form.

```python
#!/usr/bin/env python3
"""
Multi-provider shared dependency audit for Brewbase.
Maps each dependency to its failure domain and DR mitigation.
"""

dependencies = [
    {
        "name": "Okta (identity provider)",
        "shared": True,
        "failure_domain": "third-party",
        "mitigation": "Break-glass IAM accounts in both cloud consoles",
        "risk_if_no_mitigation": "No human login to either cloud during Okta outage",
    },
    {
        "name": "Cloudflare (CDN + DDoS protection)",
        "shared": True,
        "failure_domain": "third-party",
        "mitigation": "Anycast CDN with health-check failover; test with Cloudflare bypassed",
        "risk_if_no_mitigation": "Both clouds unreachable from internet during Cloudflare outage",
    },
    {
        "name": "AWS Route 53 (primary DNS)",
        "shared": False,
        "failure_domain": "aws",
        "mitigation": "GCP Cloud DNS for the standby environment; independent DNS per provider",
        "risk_if_no_mitigation": "Name resolution fails for primary if Route 53 is down",
    },
    {
        "name": "GitHub Actions (CI/CD)",
        "shared": True,
        "failure_domain": "third-party",
        "mitigation": "Existing deployments unaffected; block new deploys only. Acceptable.",
        "risk_if_no_mitigation": "No new deployments during GitHub outage",
    },
    {
        "name": "Stripe (payment processing)",
        "shared": True,
        "failure_domain": "third-party",
        "mitigation": "Queue failed payments; retry when Stripe recovers",
        "risk_if_no_mitigation": "Order payments fail regardless of cloud provider",
    },
    {
        "name": "PostgreSQL replication (AWS → GCP)",
        "shared": False,
        "failure_domain": "brewbase-data",
        "mitigation": "Async replication; RPO < 5 min measured continuously",
        "risk_if_no_mitigation": "GCP standby has stale data; data loss on failover",
    },
]

print(f"{'Dependency':<35} {'Shared?':>8} {'Domain':<20} {'Mitigation'}")
print("-" * 100)
for d in dependencies:
    shared_str = "YES ⚠️" if d["shared"] else "No"
    print(f"{d['name']:<35} {shared_str:>8} {d['failure_domain']:<20} {d['mitigation']}")
```

## 8. Knowledge check

1. Multi-provider resilience protects against all of the following EXCEPT:
   a) A single cloud provider's region going offline
   b) A cloud provider's control plane failing for one region
   c) A shared third-party identity provider (e.g., Okta) failing
   d) A cloud provider's data centre hardware failure

2. The "static stability" rule for multi-provider resilience means:
   a) The system's data never changes during a failover
   b) The system can run for at least 24 hours without calling any shared control plane or dependency
   c) Traffic is distributed statically (by fixed percentage) between providers
   d) The standby provider's resources are pre-provisioned and not scaled dynamically

3. For a Brewbase orders service with RTO = 10 minutes and RPO = 2 minutes, the appropriate DR strategy is:
   a) Backup and restore
   b) Pilot light
   c) Warm standby
   d) Active-active

4. A warm standby that runs the web tier but not the message queue is:
   a) Fully functional — the web tier handles all end-user requests
   b) A partial standby — the system appears healthy but cannot complete order processing without the message queue
   c) Not a valid DR design — all tiers must be active-active
   d) Equivalent to a pilot light — the queue will start automatically on failover

**Answers:** 1-c, 2-b, 3-c, 4-b

## 9. Best practices

1. **Audit for shared dependencies before claiming multi-provider resilience** — identity provider, DNS, CDN, and third-party APIs must be identified and their failure impact documented.
2. **State RTO and RPO from business requirements** — "as good as possible" is not an RTO; a number from the business anchors the DR design and its cost.
3. **Test the full DR definition** — a warm standby test that only validates web tier health is not a DR test; test end-to-end business function (can a customer place an order?).
4. **Measure RPO continuously** — a manual RPO check at migration time gives a point-in-time number; a replication lag metric with an alert gives a continuous guarantee.
5. **Prioritise multi-region over multi-provider** — multi-region single-cloud protects against most real failure scenarios, is 40–60% cheaper than active-active multi-cloud, and has far fewer hidden shared dependencies.

## 10. Practical assignment

1. Build the shared dependency audit for a full Brewbase deployment. Identify at least 8 dependencies, classify each as shared or provider-specific, and write a mitigation for each shared dependency.
2. For a Brewbase deployment with RTO = 1 hour and RPO = 15 minutes, design a DR architecture using the most cost-effective strategy. Calculate the monthly cost premium (compute + replication) compared to single-cloud with no DR.
3. Research the three most significant public cloud outages in 2024–2025 that affected more than one provider simultaneously. For each, identify the shared dependency that caused the correlated failure.

## 11. Lesson summary

Multi-provider resilience protects against one cloud's regional or provider outage. It does not protect against shared dependencies — identity providers, DNS resolvers, CDNs, and third-party APIs that both clouds share. These correlated failures caused most of the multi-cloud incidents in public postmortems. DR strategy selection starts from business-stated RTO and RPO: backup and restore for hours; pilot light for 20–60 minutes; warm standby for minutes; active-active for seconds. Test the full DR definition (can the business function work end-to-end?), not just the infrastructure tier. Measure RPO continuously with a replication lag metric. Prioritise multi-region before multi-provider — it covers more real failure scenarios at lower cost.

## 12. Further learning

- [AWS Disaster Recovery whitepaper](https://docs.aws.amazon.com/whitepapers/latest/disaster-recovery-workloads-on-aws/disaster-recovery-options-in-the-cloud.html) — DR strategy comparison with RTO/RPO
- [Google Cloud: Disaster recovery planning guide](https://cloud.google.com/architecture/dr-scenarios-planning-guide) — DR patterns on GCP
- [The Static Stability concept (Colm MacCárthaigh)](https://aws.amazon.com/builders-library/static-stability-using-availability-zones/) — building systems that survive control plane failures
- [Public cloud outage postmortems](https://github.com/danluu/post-mortems) — a curated list of real incident postmortems
- [AWS re:Invent: Achieving static stability for resilient architectures](https://www.youtube.com/watch?v=eXBSmWngv8E) — static stability in depth
