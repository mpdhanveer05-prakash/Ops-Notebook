# C17 AWS Cloud Engineering: Prerequisites

> Status: **draft** · 2026-11-11

## Required prior knowledge

| You need to be able to... | Taught in | Used in |
|---|---|---|
| Explain service models, regions/AZs and shared responsibility | C16-L02, C16-L03 | M1, M4 |
| Open a cloud account safely with MFA and a budget alert | C16-L04 | C17-L01 |
| Bootstrap a VM with cloud-init and debug a failed boot | C16-L05, C16-L07 | C17-L11, C17-L15 |
| Plan CIDR ranges and public/private subnets; explain NAT and stateful vs stateless firewalls | C16-L08, C16-L09 | M2 |
| Apply a layer-by-layer reachability method | C16-L11 | C17-L10 |
| Predict policy evaluation with explicit and guardrail denies | C16-L16, C16-L18 | M1 |
| Calculate availability; explain RTO/RPO and DR strategies | C16-L21, C16-L22 | C17-L19 |
| Explain pricing dimensions and hidden cloud costs | C16-L24 | C17-L30 |
| Administer Linux: services, logs, packages, SSH | C02 | M3, M6 |
| Explain DNS, TLS, load balancing and TCP ports | C04 | L08, L16, L20 |

## Recommended prior knowledge

| Helpful to have | Taught in | Why |
|---|---|---|
| Build and run container images | C12 | Required in practice for M5 (L21, L23, L24) |
| Kubernetes objects, Helm and Gateway API | C15 | Required for the optional EKS lab (C17-LAB23) |
| Terraform/OpenTofu | C13 | Stretch goals rebuild labs as code; the capstone has an IaC option |
| Python scripting | C05 | Lambda function (L22) and the orphan finder (L30) |
| CI pipelines | C11 | Testing the OIDC role in C17-LAB03 |

Lesson IDs from other courses are given where those syllabuses exist (C16); others are cited by course ID until their
syllabuses are final.

## Self-assessment (10 questions)

1. A subnet's route table has 0.0.0.0/0 pointing at a NAT device and no route to an internet gateway. Is it public or
   private, and can its instances download packages?
2. An identity policy allows `s3:GetObject` on a bucket; the bucket policy explicitly denies requests that do not use
   TLS. A request arrives over plain HTTP. What happens?
3. Two components in series each have 99.9% availability. What is the combined availability, approximately?
4. Brewbase can lose at most 5 minutes of orders and must be back within 1 hour. Name the two objectives and their values.
5. What does a security group do with the reply to an allowed inbound request?
6. Which cloud-init log tells you why a `runcmd` step failed?
7. A VM is stopped. Name two things that can still be billed.
8. Why is a long-lived access key on a server worse than a role with temporary credentials?
9. Which Linux command shows the processes listening on TCP ports?
10. What is the difference between a liveness and a readiness check?

### Answer key

1. Private; yes, outbound through the NAT device (replies return via NAT; inbound connections cannot start from the internet).
2. Denied: an explicit deny overrides any allow.
3. About 99.8% (0.999 × 0.999 ≈ 0.998).
4. RPO 5 minutes, RTO 1 hour.
5. Allows it automatically: security groups are stateful.
6. `/var/log/cloud-init-output.log` (and `/var/log/cloud-init.log` for module detail; `cloud-init status --long`).
7. Attached block storage (disks/volumes and snapshots) and reserved or attached public IPv4 addresses.
8. It never expires, can be copied and reused anywhere, and must be rotated by hand; role credentials expire
   automatically and are tied to the workload.
9. `ss -ltnp`.
10. Liveness says the process should be restarted if it fails; readiness says whether it should receive traffic now.

**Scoring.** Questions 1-8 and 10 check C16; question 9 checks C02.
- Fewer than 7 of questions 1-8 and 10 right: complete **C16** first (at least M3, M5 and M6).
- Question 9 wrong: review the first modules of **C02 Linux** before M3.
- 8 or more right: start the course.

## Hardware, software and accounts

- **Computer:** any machine that runs a browser and a terminal; 8 GB RAM is enough (labs run in AWS). Docker needs about
  4 GB free for image builds in M5.
- **Software:** AWS CLI v2 (or AWS CloudShell in the browser), jq, Python 3, Docker or Podman, Git; optional eksctl,
  kubectl, Helm, Terraform or OpenTofu.
- **Account:** one AWS account that is yours alone. New accounts start on the Free plan (DEP-17): up to 6 months and up
  to USD 200 in credits; when it ends, the account is suspended unless upgraded. If you sign up through the new
  project-based flow, set a project spend limit in L01. Do not use an employer's production account. If AWS asks for a
  payment method, set the budget alert in L01 before anything else.
- **Learners without an AWS account:** every lab has a written walkthrough with expected outputs, and the design labs
  (L19) are free, but the skill validations need an account.

## Skip guidance for experienced learners

| If you can already... | You may test out of | How to test out |
|---|---|---|
| Set up IAM roles, policies and SCPs and debug AccessDenied | M1 (still do L01 for the budget) | Complete C17-LAB05 within 60 minutes without hints |
| Build and debug VPCs (routes, SGs, NACLs, endpoints) | M2 | Complete C17-LAB10 within 60 minutes |
| Run EC2 with launch templates, snapshots and S3 policies | L11-L14 | Complete C17-LAB15 within 45 minutes |
| Build ALB + ASG + RDS Multi-AZ | L16-L18 | Complete C17-LAB20 within 60 minutes |
| Run ECS on Fargate and EKS with access entries | L21, L23 | Complete C17-LAB24 within 60 minutes |

Nobody tests out of the capstone (L31), the game day (L32) or the skill validations. Engineers holding a current AWS
associate certification typically move quickly through M1-M3 and spend their time on the troubleshooting labs, M4-M7
and the capstone.
