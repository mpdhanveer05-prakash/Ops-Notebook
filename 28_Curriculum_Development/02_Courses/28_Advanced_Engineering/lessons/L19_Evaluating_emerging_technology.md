---
id: C28-L19
title: "Evaluating emerging technology and capstone"
course: C28
module: C28-M7
lesson_number: 19
status: draft
validated_on: null
level: specialist
type: capstone
estimated_minutes: 180
---

## 1. Lesson introduction

The hardest part of infrastructure engineering at the advanced level is not implementing technology — it is deciding which technology to implement. The ecosystem produces new projects at a rate that exceeds anyone's ability to evaluate them thoroughly. CNCF alone has 170+ projects across sandbox, incubating, and graduated stages. Vendors present compelling demos at KubeCon that look nothing like production six months later. Licence changes, acquisitions, and community fractures can strand your investment. This lesson covers a rigorous framework for evaluating emerging technology, the signals that separate genuine progress from hype, and the Brewbase AI platform capstone: a structured recommendation for which of the technologies covered in C28 to adopt, in which order, with explicit risk assessment.

## 2. Prerequisites

- C28-L01 through C28-L18 (all prior lessons in this course)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Distinguish hype from evidence for an emerging technology claim
2. Use CNCF maturity stages as one input (not the only input) to adoption decisions
3. Identify licence change and acquisition risks as part of technology due diligence
4. Run a proof-of-concept with explicit success criteria and time-box
5. Calculate total cost of ownership (people + ops + hardware)
6. Assess reversibility and design an exit plan before adopting
7. Write a structured technology recommendation for the Brewbase AI platform

## 4. Conceptual explanation

### Hype vs evidence

**The hype cycle in infrastructure:** A project is announced at a major conference. It solves a real problem. Early adopters share success stories (selection bias: they don't write blog posts about failures). Vendors add it to their product suites. Job postings require it. Teams adopt it without clear success criteria. Problems emerge at scale. The community splits or the project stagnates.

**Evidence signals to look for:**

| Signal | Weak evidence | Strong evidence |
|---|---|---|
| Performance claim | "10× faster than alternative" in a vendor blog | Reproducible benchmark with published code and methodology |
| Production readiness | "Used by Netflix/Spotify" in a testimonial | Named, verifiable deployment with stated scale and duration |
| Community health | GitHub stars | Commit frequency, response time to issues, number of distinct contributors, CVE response speed |
| Stability | "API stable since v1.0" | Breaking change history, semantic versioning compliance, deprecation policy |
| Support model | "Active Slack community" | Named companies with paid support contracts, roadmap transparency |

```python
from dataclasses import dataclass, field
from datetime import date


@dataclass
class TechnologyEvaluation:
    name: str
    version: str
    cncf_stage: str | None   # "sandbox" / "incubating" / "graduated" / None
    evaluation_date: date

    # Evidence
    reproducible_benchmarks: bool = False
    named_production_users: list[str] = field(default_factory=list)
    commit_frequency_per_month: int = 0  # GitHub commits last 30 days
    cve_avg_fix_days: float | None = None   # average days to fix a CVE
    breaking_changes_last_year: int = 0

    # Risks
    licence: str = "unknown"            # Apache-2.0, MIT, SSPL, BSL, etc.
    has_single_vendor_control: bool = False
    acquisition_risk: str = "low"       # low / medium / high
    exit_plan: str = ""

    # Cost
    engineers_to_operate: float = 0.0  # FTE months per year
    hardware_cost_per_month_usd: float = 0.0
    training_cost_usd: float = 0.0

    def recommendation(self) -> str:
        """Return adoption recommendation: adopt / trial / hold / avoid."""
        score = 0

        # Positive signals
        if self.cncf_stage == "graduated":
            score += 3
        elif self.cncf_stage == "incubating":
            score += 2
        elif self.cncf_stage == "sandbox":
            score += 1

        if self.reproducible_benchmarks:
            score += 2
        if len(self.named_production_users) >= 3:
            score += 2
        if self.commit_frequency_per_month >= 20:
            score += 1
        if self.cve_avg_fix_days and self.cve_avg_fix_days < 30:
            score += 1

        # Risk penalties
        if self.licence not in ("Apache-2.0", "MIT", "BSD-3-Clause"):
            score -= 3
        if self.has_single_vendor_control:
            score -= 1
        if self.acquisition_risk == "high":
            score -= 2
        if self.breaking_changes_last_year > 2:
            score -= 1

        if score >= 7:
            return "adopt"
        elif score >= 4:
            return "trial"
        elif score >= 2:
            return "hold"
        else:
            return "avoid"
```

### CNCF maturity stages

CNCF maturity stages are a useful signal but not a decision alone:

| Stage | Meaning | Your interpretation |
|---|---|---|
| Sandbox | Early stage, promising but unproven | Experiment in non-production |
| Incubating | Growing adoption, governance in place | Trial in staging; production with risk acceptance |
| Graduated | Mature, proven at scale, strong governance | Generally safe for production adoption |
| Archived | Unmaintained | Do not adopt; plan migration if currently using |

**CNCF stage is not production readiness.** A graduated project can still be wrong for your workload. A sandbox project can be stable and well-maintained. Use CNCF stage as one input, alongside production user evidence and community health.

### Licence and acquisition risks

The 2024 Redis SSPL licence change (DEP-25 in this course) and the 2024 HashiCorp BSL licence change (Terraform, Vault, Consul) demonstrated that widely-adopted open-source projects can change licence terms in ways that restrict certain uses. The SSPL and BSL are not OSI-approved open source licences.

**Licence risk checklist:**

| Risk | Question | Red flag |
|---|---|---|
| Licence change | Has the project changed licences in the past? | Yes → evaluate if it can happen again |
| Single-vendor control | Does one company control the copyright? | Yes → they can change the licence |
| Acquisition risk | Could the company be acquired and the licence changed? | VC-backed companies: medium risk |
| Fork viability | If the licence changes, is there a viable fork? | Valkey (Redis), OpenTofu (Terraform) |

### Proof of concept framework

A PoC without success criteria is a demo, not an evaluation.

```python
@dataclass
class ProofOfConcept:
    technology: str
    duration_weeks: int
    success_criteria: list[str]
    failure_criteria: list[str]      # conditions that stop the PoC early
    scope: str                       # what is IN the PoC
    out_of_scope: str                # what is explicitly OUT
    team_members: list[str]
    engineering_days_budget: int


BREWBASE_LLMD_POC = ProofOfConcept(
    technology="llm-d (CNCF sandbox, 2026)",
    duration_weeks=4,
    success_criteria=[
        "TTFT p99 < 500ms under 50 concurrent users (measured)",
        "Prefix cache hit rate > 60% for Brewbase system prompt reuse",
        "Cost per million tokens < $1.50 on g5.xlarge spot",
        "Team can operate the stack without llm-d maintainer support after 2 weeks",
    ],
    failure_criteria=[
        "Any data loss or silent correctness error in model output",
        "More than 2 P2 bugs found in the CNCF issue tracker unresolved > 30 days",
        "Team unable to debug an incident without llm-d maintainer help",
    ],
    scope="Serve Brewbase menu recommendation model on single-AZ staging cluster",
    out_of_scope="Multi-AZ, production traffic, PII data, demand-forecast model",
    team_members=["platform-engineer-1", "ml-engineer-1"],
    engineering_days_budget=20,
)
```

### Total cost of ownership

```python
def compute_tco(
    hardware_cost_monthly_usd: float,
    engineer_fte_fraction: float,       # e.g. 0.25 = 1 engineer 25% of their time
    engineer_annual_cost_usd: float,    # fully loaded (salary + benefits + overhead)
    training_cost_usd: float,           # one-time
    migration_cost_usd: float,          # one-time
    evaluation_period_months: int = 24,
) -> dict:
    """
    Total cost of ownership over the evaluation period.
    """
    hardware_total = hardware_cost_monthly_usd * evaluation_period_months
    engineering_total = engineer_fte_fraction * engineer_annual_cost_usd * (evaluation_period_months / 12)
    one_time_costs = training_cost_usd + migration_cost_usd

    total = hardware_total + engineering_total + one_time_costs
    per_month = total / evaluation_period_months

    return {
        "hardware_total_usd": round(hardware_total, 0),
        "engineering_total_usd": round(engineering_total, 0),
        "one_time_usd": round(one_time_costs, 0),
        "total_24m_usd": round(total, 0),
        "per_month_usd": round(per_month, 0),
        "evaluation_period_months": evaluation_period_months,
    }
```

### Reversibility and exit plans

Before adopting a technology, design the exit:
- **Data portability:** Can you export your data in a standard format? (Iceberg → S3 Parquet: yes. Proprietary vector store: no.)
- **Migration path:** What is the migration plan if you need to switch? How long does it take?
- **Blast radius of adoption:** How many systems depend on it? A feature store adopted by 20 models is harder to exit than a monitoring tool.
- **Lock-in mechanisms:** Proprietary APIs, non-portable config formats, vendor-only extensions.

**Exit plan template:**

```markdown
Technology: llm-d (CNCF sandbox)
Exit trigger: (a) llm-d is archived/abandoned, (b) TTFT p99 fails SLO for >48h, (c) licence changes

Exit plan:
1. KServe with standard vLLM InferenceService already deployed in parallel (always keep)
2. llm-d routes traffic to the same vLLM pods as KServe; removing llm-d reverts to KServe routing (< 1 hour)
3. No proprietary data formats; all model weights on S3 in standard GGUF/SafeTensors
4. Exit cost estimate: 8 engineering hours to remove llm-d routing layer
5. Exit completeness: 100% — no llm-d-specific data or format lock-in
```

## 5. Brewbase AI Platform Capstone Recommendation

**Context:** Brewbase wants to build an AI platform that serves:
1. The demand-forecast model (batch, existing, in production)
2. The menu recommendation LLM (online, new, Llama 3.1 8B)
3. Future models for customer support, pricing, and operations

**Technology stack recommendation:**

| Layer | Recommendation | CNCF stage | Adoption phase |
|---|---|---|---|
| Model training | Argo Workflows + Kueue | Graduated + Incubating | Adopt now |
| Experiment tracking | MLflow 3 | CNCF non-member (Apache) | Adopt now |
| Batch inference | KServe (sklearn/raw mode) | Incubating | Adopt now |
| Online inference | KServe + vLLM | Incubating | Adopt now |
| LLM routing | Gateway API Inference Extension | In progress (SIG Network) | Trial in 6 months |
| Distributed LLM | llm-d | Sandbox (2026) | PoC in 12 months |
| Feature store | Feast + Valkey | Incubating | Adopt in Q1 2026 |
| Data lakehouse | Apache Iceberg | CNCF graduated | Adopt now |
| Model monitoring | Evidently | Non-CNCF (Apache) | Adopt in Q2 2026 |
| GPU fleet | NVIDIA GPU Operator + DCGM | NVIDIA-managed | Adopt with GPU nodes |
| Security | SPIRE + Tetragon | Incubating + Sandbox | Trial SPIRE, evaluate Tetragon |
| Cost | OpenCost | CNCF sandbox | Adopt now |

**Phased rollout:**

```
Phase 1 (Q4 2025): Foundations
  ✓ Argo Workflows for ML pipelines
  ✓ MLflow 3 for experiment tracking
  ✓ KServe (demand-forecast in production)
  ✓ OpenCost for GPU cost visibility

Phase 2 (Q1 2026): Online inference and features
  ✓ KServe + vLLM for Llama 3.1 8B menu recommendation
  ✓ Feast + Valkey for online feature serving
  ✓ Evidently for drift monitoring

Phase 3 (Q2-Q3 2026): Scale and observability
  ✓ Apache Iceberg for data lakehouse
  ✓ SPIRE for workload identity
  ✓ Gateway API Inference Extension trial
  ✓ DCGM Exporter + GPU fleet monitoring

Phase 4 (Q4 2026+): Advanced LLM infrastructure
  ~ llm-d PoC if sandbox project has 6+ months of stability
  ~ Tensor/pipeline parallelism for 70B+ models
  ~ Cost per million tokens optimisation
```

**Risk register:**

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| vLLM API breaking changes | Medium | High | Pin vLLM version; test upgrades in staging 4 weeks before production |
| llm-d sandbox abandonment | High (sandbox projects) | Low (Phase 4 only) | KServe remains primary; llm-d is an enhancement layer |
| MLflow licence change | Low (Apache Foundation) | High | Apache Software Foundation governance prevents unilateral licence change |
| GPU hardware shortage | Medium | High | Use spot instances + fallback to CPU for small models |
| Feast maintenance burden | Medium | Medium | 2 engineers know the stack; documented runbooks for common failures |

## 6. Architecture diagram

```mermaid
graph TD
    ORDERS["Brewbase orders\n(Iceberg, S3)"]
    FLINK["Flink\n(streaming features)"]
    FEAST_OFF["Feast offline\n(historical)"]
    FEAST_ON["Feast online\n(Valkey, <1ms)"]
    ARGO["Argo Workflows\n(training pipelines)"]
    MLFLOW["MLflow 3\n(experiments + registry)"]
    KSERVE_BATCH["KServe batch\n(demand-forecast)"]
    KSERVE_LLM["KServe + vLLM\n(menu LLM)"]
    GW_INF["Gateway API\nInference Extension"]
    DCGM["DCGM Exporter\n(GPU health)"]
    OPENCOST["OpenCost\n(GPU cost)"]
    EVIDENTLY["Evidently\n(drift monitoring)"]

    ORDERS --> FLINK --> FEAST_OFF --> FEAST_ON
    FEAST_OFF --> ARGO --> MLFLOW
    MLFLOW -->|"champion model"| KSERVE_BATCH
    MLFLOW -->|"LLM artefacts"| KSERVE_LLM
    FEAST_ON --> KSERVE_BATCH
    KSERVE_LLM --> GW_INF
    KSERVE_BATCH --> EVIDENTLY
    DCGM --> OPENCOST
```

## 7. Lab: C28-LAB19 — Capstone: Write a Brewbase AI Platform technology recommendation

**Assignment:** Write a 2-page technology recommendation for one of the technologies evaluated in C28, using the framework from this lesson.

```python
# Evaluation template (complete one for a chosen technology)

EXAMPLE_EVALUATION = TechnologyEvaluation(
    name="Tetragon",
    version="1.3",
    cncf_stage="incubating",
    evaluation_date=date(2025, 11, 26),

    reproducible_benchmarks=False,   # No published CPU overhead benchmark methodology
    named_production_users=["Isovalent", "CERN", "SUSE"],
    commit_frequency_per_month=85,
    cve_avg_fix_days=14.0,
    breaking_changes_last_year=1,

    licence="Apache-2.0",
    has_single_vendor_control=True,  # Isovalent/Cisco controls most commits
    acquisition_risk="medium",        # Cisco acquired Isovalent in 2024
    exit_plan=(
        "Replace with Falco (syscall rules) for detection, "
        "remove Tetragon TracingPolicies; migration: 3-5 engineering days"
    ),

    engineers_to_operate=0.1,         # 10% of 1 FTE per year
    hardware_cost_per_month_usd=0.0,  # DaemonSet, no additional hardware
    training_cost_usd=2000.0,         # 2-day team training
)

recommendation = EXAMPLE_EVALUATION.recommendation()
print(f"Tetragon recommendation: {recommendation}")
# → score: cncf incubating (+2) + 3 named users (+2) + commits (+1) + CVE fix (<30d, +1)
#          - single vendor control (-1) + Apache licence (+0)
# → score: 5 → "trial"
```

**Deliverable format:**

```
Technology: [Name and version]
CNCF stage: [sandbox/incubating/graduated/non-CNCF]
Recommendation: [adopt/trial/hold/avoid]

Evidence:
- Production users: [3+ named examples with scale]
- Benchmark: [reproducible or not; source]
- Community health: [commit frequency, maintainer count, CVE response]

Risks:
- Licence: [Apache/MIT/SSPL/BSL] — [risk assessment]
- Vendor control: [single vendor or broad community]
- Acquisition risk: [low/medium/high with rationale]

Total cost of ownership (24 months):
- Hardware: $X/month
- Engineering: X FTE fraction × $Y/year = $Z total
- Training + migration: $W one-time
- Total 24-month TCO: $T

Exit plan:
- Trigger conditions: [3 specific conditions]
- Migration path: [specific steps, duration, cost]
- Data portability: [standard format or not]

PoC success criteria (if recommending trial):
- [3-5 measurable criteria with specific numbers]
- Duration: [X weeks], Budget: [Y engineering days]
```

## 8. Real-world engineering examples

**Monzo (evidence-based KServe adoption):** Monzo's ML platform team evaluated KServe against two alternatives (BentoML and Seldon) over 6 weeks. Their success criteria were specific: p99 latency < 100ms, model reload in < 2 minutes, support for the OIP v2 protocol, Helm-managed installation, and at least 3 named production references at > 10 req/s. KServe met all criteria. BentoML failed on OIP v2 (not implemented at the time). Seldon met all criteria but their evaluation team rated its operational complexity higher. The written evaluation document with criteria and scores was the decision record — not "KServe is popular."

**Zalando (Kafka licence-change response — same pattern as Redis):** Apache Kafka has not changed licence, but Zalando's platform team documents "licence stability" for every critical infrastructure dependency. When HashiCorp changed Terraform to BSL in 2023, Zalando had a 90-day transition plan to evaluate OpenTofu (the OSI-approved fork). They completed the migration in 60 days. Their preparation: they had already identified that all their Terraform state was in standard format (portable between Terraform and OpenTofu), and they had mapped every Terraform module that depended on HashiCorp-specific providers.

**Spotify (PoC framework for ML platform components):** Spotify evaluates every new ML platform component with a formal PoC process: 4 weeks, 2 engineers, written success criteria, written failure criteria, and a "stop early" condition. Their Feast evaluation (2022) was stopped at week 3 because one of their failure criteria was met: "feature server latency p99 > 10ms for 1000 feature lookups." The Feast online store at the time (using Redis) could not achieve this for their cardinality (100M entities). They built a custom feature store instead. The PoC failure was valuable — they avoided a year of technical debt.

## 9. Knowledge check

1. CNCF graduation status is a sufficient signal for adopting a project in production because:

   a) CNCF graduated projects have passed security audits and are therefore free of CVEs
   b) It is not sufficient alone — CNCF graduation indicates that a project has demonstrated production adoption, governance maturity, and community health criteria, but it does not guarantee the project is right for your workload; a graduated project may have the wrong performance characteristics, the wrong operational model, or the wrong abstraction for your use case; graduation is a strong positive signal (the project is not about to be abandoned, has real users, has a security policy) but should be combined with: reproducible benchmarks for your specific workload, evidence from users with similar scale, and a PoC with explicit success criteria before production adoption
   c) CNCF graduated projects include a production support SLA from the CNCF
   d) Graduated projects cannot change licence terms because CNCF holds the copyright

2. The correct response when a critical infrastructure dependency (like Redis) changes to a non-OSI licence is:

   a) Continue using it — the licence change typically does not apply retroactively to existing deployments
   b) Evaluate the specific licence change's impact on your use case; identify whether a viable OSI-licensed fork exists (Valkey for Redis, OpenTofu for Terraform); run a PoC with the fork to validate functional equivalence; plan and execute a migration with a defined timeline; the goal is to avoid being on a dependency that can restrict your operations in the future with no alternative; the history shows that licence changes are often followed by further restrictions or acquisition; a viable fork maintained by a neutral foundation (Linux Foundation for Valkey, OpenTofu Foundation) reduces the risk of being stranded
   c) Petition the company to revert the licence change; organise the community to pressure them
   d) Adopt the dependency immediately before the licence change takes effect to be grandfathered under the old terms

3. The most important element of a PoC that distinguishes it from a demo is:

   a) The PoC must run on production data (not synthetic data) to be valid
   b) Pre-defined, measurable success criteria and failure criteria — without these, any outcome can be declared success in retrospect; "it worked in our demo" is not a PoC result; a valid PoC states, before it begins, what specific measurements constitute success (e.g. "TTFT p99 < 500ms under 50 concurrent users") and what constitutes failure (e.g. "any data loss or silent correctness error"); the team evaluating it must be different from the team that built the demo; the PoC scope must explicitly state what is out of scope to prevent scope creep; a time-box and engineering-day budget prevent indefinite extensions
   c) The PoC must be presented at a conference or external audience to be considered valid
   d) The PoC must run for at least 90 days to collect statistically significant performance data

4. When calculating total cost of ownership for a new data platform component (e.g. Feast), the most commonly underestimated cost is:

   a) Hardware costs — GPU instances are expensive and dominate the TCO
   b) Engineering time for ongoing operations — the hardware cost of running Feast (a few Kubernetes pods) is negligible; the dominant cost is engineers' time: defining feature views, debugging materialisation failures, maintaining the online/offline store sync, handling Valkey capacity planning, upgrading Feast versions, and training new team members; teams consistently underestimate this because they budget for the initial setup (a week) but not for the ongoing maintenance (10-25% of one FTE per year); a component that takes 2 engineers 10% of their time to operate costs $40,000-$80,000/year in engineering TCO (at $200k-$400k fully loaded cost per engineer), which often exceeds the hardware cost of the entire platform
   c) Licence costs — Apache-licensed projects have hidden fees for production use
   d) Network egress costs between the offline store (S3) and online store (Valkey) for feature materialisation

**Answers:** 1-b, 2-b, 3-b, 4-b

## 10. Practical assignment (Capstone)

Using the evaluation framework from this lesson, write a structured technology recommendation for ONE technology from C28 (choose one not in the main recommendation table or argue for a different adoption phase):

1. **Choose a technology** and state which module it comes from (e.g. Tetragon from C28-M3, llm-d from C28-M5, Evidently from C28-M6).
2. **Complete the TechnologyEvaluation dataclass** with real research on the current state of the technology (GitHub stars, commit frequency, named users, licence, CNCF stage, CVE history).
3. **Call `recommendation()`** to get a machine-generated recommendation. Do you agree with it? Why or why not?
4. **Write a 1-page recommendation document** in the format from Section 6 (Lab), including: evidence, risks, 24-month TCO estimate, exit plan, and PoC criteria (if recommending trial).
5. **State one thing the scoring algorithm misses** that would change your recommendation.

## 11. Course summary

C28 Advanced Engineering covered the full breadth of specialised infrastructure engineering in 2025-2026:

**Module 1 (Multi-cluster Kubernetes):** Fleet operations, Cluster API, Argo CD ApplicationSets, Karmada, MCS API for multi-cluster service discovery.

**Module 2 (eBPF):** Cilium for kube-proxy replacement and identity-based network policy; Hubble for flow observation; bpftrace, Inspektor Gadget, and Beyla for eBPF-based observability.

**Module 3 (Platform architecture and security):** Knative Serving, vCluster, Crossplane; SPIFFE/SPIRE, ValidatingAdmissionPolicy + CEL, Tetragon, ML supply-chain security.

**Module 4 (ML serving):** ML lifecycle and MLOps maturity; MLflow 3; Argo Workflows + Kueue; KServe with scikit-learn and vLLM runtimes; inference SLOs, cold start, autoscaling.

**Module 5 (GPU and LLM):** GPU hardware (HBM, NVLink, InfiniBand); GPU Operator, time-slicing, MPS, MIG, DRA; LLM inference fundamentals (prefill/decode, VRAM, quantisation, continuous batching, paged attention, TTFT/ITL); KServe + vLLM + llm-d at scale; cost per million tokens.

**Module 6 (MLOps and data platform):** RAG with pgvector, Ragas evaluation, OTel GenAI, guardrails; model drift detection (PSI, KS, Jensen-Shannon, Evidently); data lakehouse (Iceberg + Spark), Feast + Valkey feature store, OpenLineage.

**Module 7 (AI-assisted ops and emerging tech):** Prompt injection through operational data; MCP with least privilege; human-in-the-loop approval; technology evaluation framework; reversibility and exit plans; Brewbase AI platform capstone.

## 12. Further learning

- [CNCF landscape and maturity](https://landscape.cncf.io/)
- [CNCF due diligence process](https://github.com/cncf/toc/blob/main/process/due-diligence-guidelines.md)
- [Technology Radar (ThoughtWorks)](https://www.thoughtworks.com/radar)
- [The CNCF annual survey](https://www.cncf.io/reports/cncf-annual-survey-2024/)
- [Hype Cycle for emerging technologies (Gartner)](https://www.gartner.com/en/research/methodologies/gartner-hype-cycle)
