# C17 AWS Cloud Engineering

> Status: **draft** (syllabus only; lessons not yet written, nothing has been tested) · Version 0.1 · 2026-11-11
> Part D, Cloud engineering · Level: beginner → advanced · About 88 hours · 32 lessons in 7 modules
> First-cloud choice group: AWS is the **default** first cloud (C17, C18 or C19)

## The pitch

In C16 you designed how Brewbase, the coffee-chain ordering system, should run in a cloud. Now you build it on AWS.
You start with a locked-down account and one EC2 instance, and finish with Brewbase running across three availability
zones behind a load balancer, with Auto Scaling, a Multi-AZ PostgreSQL database, containers on Fargate, an
event-driven notification function, alarms that actually page you, an audit trail, and a bill you can explain. You
meet each AWS service when the architecture needs it, not as a list of definitions, and you break and repair the
environment in every module, because most real AWS work is diagnosing why something does not connect, start or scale.

## Who it is for

- Learners who finished C16 and chose AWS (the default for most paths: AWS appears in 49% of international and 58% of
  Indian postings in our research)
- Linux and network administrators moving into cloud or DevOps roles at AWS-based employers
- Developers who deploy to AWS and need to secure and troubleshoot what they deploy

## What you will be able to do

- Secure an account with MFA, least-privilege roles, temporary credentials, guardrail policies and spend controls
- Build and troubleshoot a multi-AZ VPC with routing, security groups, network ACLs, endpoints and DNS
- Run, back up and recover EC2 workloads with EBS, S3 and AWS Backup
- Make Brewbase highly available with ALB, Auto Scaling and RDS Multi-AZ, and design a multi-region DR pattern
- Run containers on ECS with Fargate, provision EKS with access entries and Pod Identity, and build with Lambda
- Operate with CloudWatch, CloudTrail, AWS Config and Systems Manager; protect with KMS, Secrets Manager, GuardDuty and
  Security Hub
- Diagnose IAM denials, unreachable subnets, 502s, failing tasks and silent alarms from evidence
- Find and remove cost waste and defend an architecture in a Well-Architected review

## How the course is organised

| Module | Title | Lessons | Break-the-machine lab |
|---|---|---|---|
| C17-M1 | A secure AWS foundation | L01-L05 | Five IAM denials (L05) |
| C17-M2 | Brewbase's network on AWS | L06-L10 | The private subnet that cannot talk (L10) |
| C17-M3 | Compute and storage for Brewbase | L11-L15 | Instances that will not start or connect (L15) |
| C17-M4 | Making Brewbase highly available | L16-L20 | 502s and unhealthy targets (L20) |
| C17-M5 | Containers and serverless on AWS | L21-L24 | Container tasks that will not start (L24) |
| C17-M6 | Operating and securing Brewbase on AWS | L25-L29 | The alarm that never fired (L29) |
| C17-M7 | Cost control and the Brewbase capstone | L30-L32 | Capstone game day (L32) |

## Time

About 73 hours of lessons and labs plus about 15 hours of assignments and skill validations: **about 88 hours**.
At 8 hours a week, plan for 11-12 weeks. The capstone (L31) needs one uninterrupted day so it can be destroyed the
same day.

## Environment you need

- AWS CLI v2 locally or AWS CloudShell (Cloud9 is closed to new customers, DEP-16)
- Docker or Podman to build images; jq; Python 3
- eksctl and kubectl for the optional EKS lab (C17-LAB23)
- Optional: Terraform or OpenTofu, to rebuild labs as code after C13
- One AWS account. New accounts (since 2025-07-15) start on a **Free plan** with up to 6 months and up to USD 200 in
  credits (DEP-17); a newer project-based sign-up with spend limits is rolling out since September 2026.

## Cost

- **Core labs (cloud-free):** about USD 0-3 in total if you follow the cleanup steps.
- **Optional labs (cloud-paid):** load balancers, Auto Scaling, Fargate, EKS, the capstone and the game day: about
  USD 15-35 in total if each is deleted the same day, normally covered by Free plan credits.
- **If forgotten:** EKS control plane about USD 75 per month, NAT gateway about USD 30-35 per month plus data, ALB about
  USD 16-25 per month. All prices are ranges; verify current pricing.
- Lesson 1 creates a budget (or project spend limit) before anything billable exists. Every lab ends with a cleanup
  script and a listing that must come back empty.
- Joining AWS Organizations upgrades a Free plan account to the Paid plan and ends its credits, so the organisation lab
  is designed to work without creating one.

## How to study it

1. Do the labs in order: later labs reuse the VPC, roles and launch template from earlier ones (IDs are saved to a file).
2. Run every cleanup step the same day, and check the budget email folder weekly.
3. In troubleshooting labs, do not read the setup script before you have a diagnosis.
4. Keep your incident notes; the game day (L32) and skill validation C17-SV2 expect the same format.
5. Finish with the three skill validations. They, not lesson completion, mark the course complete.

## After this course

C13 Terraform (rebuild the capstone as code), C15 Kubernetes (if not done), then a specialisation: C21 DevSecOps,
C22 SRE, C25 Observability or C27 FinOps. Projects: P06, and support for P14 (cloud backup) and P19 (highly available
cloud architecture).

## Status

Draft syllabus. Lessons, labs and setup scripts will be written from `syllabus.yaml`. Nothing has been executed or
validated. `Course_Syllabus.md`, `Learning_Objectives.md` and `Further_Reading.md` are generated by
`_tools/build_curriculum.py`.
