# C21 DevSecOps Engineering

> Status: **draft** (syllabus only; no lessons written, nothing tested) · Version 0.1 · 2026-11-11
> Part E (Specialisations) · Level: intermediate → advanced · About 100 hours
> Full design: [`syllabus.yaml`](syllabus.yaml) · Generated views: `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md`

## In one paragraph

Security that arrives at the end of a release is a meeting; security built into the pipeline is a habit. In this
course you take Brewbase, our coffee-shop ordering system, and make its delivery secure without making it slow. You
threat-model it, attack a vulnerable copy, then add secret scanning, static and dynamic testing, dependency and image
scanning to its pipelines and learn to turn the resulting noise into decisions. You then prove where every image came
from with SBOMs, Sigstore signatures and SLSA provenance, enforce rules at the Kubernetes API with OPA Gatekeeper and
Kyverno, remove static credentials with Vault or OpenBao, detect attackers with Falco and lead a security incident
from first alert to written report.

## Who it is for

- DevOps engineers who own pipelines and now have to make them secure and auditable
- Learners on the **DevSecOps Engineer** path (core course) and Platform, Cloud and Cloud DevOps learners (recommended)
- Platform engineers who must enforce guardrails such as "signed images only"
- Application security engineers who want their checks automated inside delivery

## What you will be able to do

- Threat-model a multi-service application and trace each threat to a control
- Run and tune Gitleaks, Semgrep CE/Opengrep, SonarQube, ZAP, OSV-Scanner, Trivy and Checkov in CI
- Prioritise vulnerabilities with CVSS v4.0, EPSS, known-exploited data and reachability, and write VEX statements
- Generate SBOMs, sign images with cosign, attach and verify build provenance
- Harden CI/CD against the OWASP CI/CD Top 10
- Write and test policy as code (Rego, Conftest, Gatekeeper, Kyverno) and roll it out without breaking clusters
- Deliver dynamic, short-lived secrets to workloads and apply least privilege to people, pipelines and workloads
- Detect runtime threats with Falco, assemble compliance evidence and lead a container-compromise response

## How the course is organised

| Module | Title | Lessons | Hours (lessons) |
|---|---|---|---|
| C21-M1 | Thinking like an attacker about delivery | 3 | 6.5 |
| C21-M2 | Finding flaws in code and in the running application | 5 | 11.0 |
| C21-M3 | Dependencies and vulnerability management | 2 | 5.5 |
| C21-M4 | Container and infrastructure-code security | 3 | 7.0 |
| C21-M5 | Software supply-chain integrity | 4 | 10.0 |
| C21-M6 | Policy as code and admission control | 4 | 9.5 |
| C21-M7 | Secrets, identity and Zero Trust | 4 | 10.0 |
| C21-M8 | Detection, compliance and response | 4 | 11.0 |

29 lessons, 28 labs, 7 of which start from a deliberately broken environment ("break the machine" labs).

## Time

About **70 hours** of lessons and in-lesson labs, plus about **30 hours** of practical assignments: roughly 100 hours,
or 10-12 weeks at 8-10 hours a week. Projects P12 and P17 are extra (see `04_Projects`).

## Environment you need

- A laptop with 16 GB RAM (8 GB works for modules 1-5; modules 6-8 run kind with several controllers)
- Docker Engine or Podman with Compose v2, kind, kubectl, Helm 4
- A local OCI registry container and a local Git server with an Actions-compatible runner (Forgejo), or a free public GitHub repository
- Scanners run as containers or single binaries; every lab pins and records versions
- **Cost: free.** One lab (C21-LAB16) uses a free public GitHub repository for keyless signing and attestations. Snyk and SonarQube Cloud are optional free tiers, always next to an open-source alternative.

## How to study it

1. Do modules in order: each control assumes the one before (you sign images in M5 that you enforce in M6).
2. Do every lab, including the broken-environment ones. Write the short incident note each time; the skill
   validations grade it.
3. Keep one Brewbase fork for the whole course. By module 8 it becomes your P17 portfolio piece.
4. Use the knowledge checks for self-study; use the skill validations C21-SV1 to SV4 to prove skill.

## Prerequisites in short

Required: C11 CI/CD Engineering and C12 Docker. Recommended: C13 Terraform, C15 Kubernetes (needed from module 6),
C05 Python. See [Prerequisites.md](Prerequisites.md) for the self-assessment and skip guidance.

## Projects

- **P12 Secure CI/CD implementation** (intermediate): possible after module 5
- **P17 Complete DevSecOps pipeline** (advanced): the capstone after module 8

## What changed recently (read older tutorials with care)

Semgrep OSS is now Semgrep Community Edition and Opengrep is its open fork (DEP-32); SonarQube products were renamed
(DEP-33); OWASP ZAP is now ZAP by Checkmarx with new image locations (DEP-34); tfsec moved into Trivy and Terrascan
is archived (DEP-11a, DEP-11c); Docker Content Trust is being shut down in favour of Sigstore and Notation (DEP-52);
Vault is under the BSL and OpenBao is the open fork (DEP-36); the OWASP Top 10:2025 renumbered categories (DEP-41).

## Status

Draft syllabus written 2026-11-11. Lessons, labs, diagrams and assessments are not written yet. Nothing in this
course has been executed or validated.
