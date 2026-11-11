# C19 Google Cloud Engineering: Prerequisites

> Status: **draft** · 2026-11-11

## Required prior knowledge

| You need to be able to... | Taught in | Used in |
|---|---|---|
| Explain service models, regions/zones and shared responsibility | C16-L02, C16-L03 | M1, M6 |
| Open a cloud account safely with MFA and a budget | C16-L04 | C19-L01 |
| Bootstrap a VM with cloud-init and debug a failed boot | C16-L05, C16-L07 | C19-L08, C19-L11 |
| Plan subnets; explain NAT, stateful firewalls and private service access | C16-L08 to C16-L10 | M2 |
| Apply a layer-by-layer reachability method | C16-L11 | C19-L07 |
| Predict access decisions with allow and deny policies | C16-L16, C16-L18 | M1 |
| Explain managed database responsibilities and replication | C16-L14 | C19-L10 |
| Calculate availability; set RTO/RPO; explain DR strategies | C16-L21, C16-L22 | C19-L22 |
| Explain pricing dimensions and hidden costs | C16-L24 | C19-L21 |
| Explain DNS, TLS, load balancing, ports | C04 | M2 |

## Recommended prior knowledge

| Helpful to have | Taught in | Why |
|---|---|---|
| Build and run container images | C12 | Required in practice for M4 (L12-L16) |
| Kubernetes, Helm and Gateway API | C15 | Optional GKE lab (L15) |
| Linux basics (logs, services, SSH) | C02 | VM labs and startup-script debugging |
| Python scripting | C05 | Cloud Run function (L14) and cost sweep (L21) |
| Terraform/OpenTofu | C13 | Stretch goals and the capstone IaC option |
| One other cloud (C17 or C18) | C17, C18 | Speeds up M1-M3 considerably (see skip guidance) |

C16 lesson IDs are final; other courses are cited by course ID until their syllabuses are final.

## Self-assessment (10 questions)

1. A role is granted on a folder. Does it apply to a bucket in a project inside that folder?
2. A principal is allowed an action by an allow policy and blocked by a deny policy. What happens?
3. Why is a downloaded service account key riskier than impersonation?
4. A VM has no external IP. What two things does it need to install packages from the internet and to reach Google APIs
   privately?
5. A load balancer's backends show unhealthy, but the app works when you curl it from inside the VM. Name a likely cause.
6. A service must survive the loss of one zone. Is a zonal resource enough?
7. What does a container platform expect from a container's listening address and port, and why does 127.0.0.1 fail?
8. RPO is 5 minutes. Is a daily backup enough?
9. Why can a project keep costing money after you stop using it?
10. What is the difference between a budget alert and a spending cap?

### Answer key

1. Yes: IAM allow policies are inherited down the hierarchy.
2. Denied: deny policies are evaluated first and override allows.
3. A key is a long-lived credential that can be copied and used anywhere until revoked; impersonation issues
   short-lived tokens tied to an authorised principal and is audited.
4. A NAT path for internet egress (Cloud NAT) and private access to Google APIs (Private Google Access or Private
   Service Connect).
5. Health checks are blocked by firewall (the health-check source ranges are not allowed) or probe the wrong
   port or path.
6. No: a zonal resource fails with its zone; you need regional or multi-zone redundancy.
7. It must listen on all interfaces (0.0.0.0) on the configured port; 127.0.0.1 accepts only local connections, so the
   platform's proxy cannot reach it.
8. No: it can lose up to 24 hours of data.
9. Running or idle resources (databases, IPs, disks, snapshots, load balancers) keep billing until deleted.
10. A budget alert only notifies; a cap stops spending (on Google Cloud only by automation such as disabling billing,
    which also stops services).

**Scoring.** All questions check C16 concepts as they apply to Google Cloud, plus C12 (question 7).
- Fewer than 6 right: complete **C16** first (at least M3, M5 and M6).
- Question 7 wrong: review **C12** before M4.
- 8 or more right: start the course.

## Hardware, software and accounts

- **Computer:** any machine with a browser and terminal; 8 GB RAM is enough; Docker needs about 4 GB free for M4.
  Cloud Shell (free, browser-based) can replace a local setup for most labs.
- **Software:** Google Cloud CLI (gcloud, bq), Docker or Podman, Git, jq, Python 3; optional kubectl with
  gke-gcloud-auth-plugin, Terraform or OpenTofu.
- **Account:** a Google account and a Cloud Billing account you control. New customers get a Free Trial (USD 300 for 90
  days; payment details required for identity verification, no automatic charge until you upgrade) and Always Free
  limits that continue afterwards. Verify current terms. Many Always Free limits apply only in us-central1, us-east1
  and us-west1, so cloud-free labs use those regions even for learners in India; the latency cost is irrelevant for
  labs.
- **Organisation (optional):** organisation policies need a Google Cloud organisation (Cloud Identity Free plus a
  domain). Without one, C19-LAB03 uses the evaluation exercise instead.
- **Learners without a billing account:** every lab has a written walkthrough with expected outputs, but the skill
  validations need a project.

## Skip guidance for experienced learners

| If you can already... | You may test out of | How to test out |
|---|---|---|
| Use Google Cloud IAM, service accounts and deny policies | M1 (still do L01 for the budget) | Complete C19-LAB04 within 45 minutes |
| Build VPCs with firewall rules, Cloud NAT and load balancers | M2 | Complete C19-LAB07 within 60 minutes |
| Run Compute Engine, Cloud Storage and Cloud SQL | M3 | Complete C19-LAB11 within 60 minutes |
| Deploy to Cloud Run with Cloud Build | L12-L13 | Complete C19-LAB16 within 45 minutes |

**Second-cloud learners (finished C17 or C18):** skim L01, L05, L08 and L09 using the C16-L27 service-mapping table
and focus on the differences that matter: projects as the boundary, global VPCs, service-account-targeted firewall
rules, deny policies, the load balancer's component model and Cloud Run's container contract. Nobody tests out of the
capstone (L23), the game day (L24) or the skill validations.
