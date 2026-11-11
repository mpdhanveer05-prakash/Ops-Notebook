# C21 DevSecOps Engineering: Course Overview

> Draft · 2026-11-11 · Companion to [`syllabus.yaml`](syllabus.yaml)

## The problem space

A modern service is mostly assembled, not written: open-source packages, base images, third-party CI actions, Helm
charts and cloud APIs. Every one of those is a way in. The attacks that shaped the field in recent years were rarely
clever exploits of a team's own code. They were a poisoned build step, a compromised maintainer account, a leaked
token in a public repository, a dependency nobody knew was there, or a privileged pod that should never have been
admitted. The OWASP Top 10:2025 reflects this by adding *Software Supply Chain Failures* as a category of its own.

At the same time, teams deploy many times a day. A security review that takes a week is simply skipped. DevSecOps is
the engineering answer: put each control where it is cheapest, make it fast and precise enough that developers trust
it, prove the integrity of what you ship, and still watch production because some things will get through.

This course teaches that discipline as engineering, not as a list of scanners. Every tool appears because a specific
threat in the Brewbase threat model needs it, and every lab ends with evidence that the control works (and, in the
troubleshooting labs, evidence that it can fail silently).

## Where the course sits

- **Before:** C11 CI/CD Engineering (pipelines, pipeline secrets and OIDC, a first security check) and C12 Docker
  (images, non-root, minimal bases, a first scan). C13 Terraform introduces IaC scanning and Conftest; C15 Kubernetes
  teaches RBAC, Pod Security Admission and NetworkPolicy. C21 builds on all of these and does not re-teach them;
  lessons open with a one-paragraph refresher and link to the owner.
- **This course owns:** secure SDLC, threat modelling, SAST/DAST/SCA, secret scanning, SBOM, signing, SLSA,
  vulnerability management, OWASP, Zero Trust, IAM governance, policy as code (OPA/Gatekeeper, Kyverno, Conftest),
  Vault/OpenBao, runtime security (Falco), compliance and security incident response.
- **After:** C23 Platform Engineering reuses the policies and signed-image guardrails as platform guardrails;
  C22 SRE owns general incident management, which C21-L28 hands over to; C28 covers emerging cloud-native security.

## What the job market says

The research (381 postings, 2026-11-11) gives a clear, slightly uncomfortable picture:

- **IAM, RBAC and least privilege** appear in **17.8%** of international and **31.4%** of Indian postings. In general
  DevOps job descriptions, security mostly means identity, access and secrets handling. That is why secrets
  (M7) and least privilege (C21-L24) get full lessons with labs, and why this material matters even outside the
  DevSecOps path.
- **Named DevSecOps scanners** (SonarQube, Snyk, Trivy) are **rare**: one to three Indian postings each and rare
  internationally. They matter mainly for dedicated DevSecOps and application-security roles. We therefore teach
  scanners as interchangeable mechanisms (SAST, SCA, DAST, IaC) with one main tool and one alternative each, and
  spend the saved time on the transferable skills: triage, exceptions, VEX and gate design (C21-L10, C21-L29).
- **Policy as code** appears in about **5%** of Indian postings: a specialisation, but a growing one in platform
  roles, which is why M6 is written so platform engineers can take it on its own.
- **Incident response / on-call** appears in **47.1%** international and **55.2%** Indian postings. Security
  incidents are a subset; C21-L28 trains the security-specific parts.
- Troubleshooting is asked in 43.8% / 61.0% of postings, so seven labs start from a broken environment.

## What learners build

One Brewbase fork carried through the whole course:

1. A versioned threat model with a control map (M1)
2. A pipeline with tuned secret, SAST, SonarQube and ZAP stages and canary findings that prove each stage can fail (M2)
3. A reconciled dependency inventory and a DefectDojo backlog with owners, SLAs and VEX statements (M3)
4. Hardened images and custom IaC policies (M4)
5. SBOMs, signatures and verified provenance for every image, and a hardened workflow (M5)
6. Tested Rego policies in CI and Gatekeeper/Kyverno admission with "signed images only" (M6)
7. Dynamic database credentials delivered without a hand-written Secret, and a least-privilege access matrix (M7)
8. Falco detections, a compliance evidence pack, an incident report and the integrated end-to-end pipeline (M8)

That artefact set is the basis of project **P17**. Project **P12** can be completed after module 5.

## How it is taught

- **Problem first.** Each lesson starts from a Brewbase threat or incident, then introduces the control.
- **Attack, then defend.** Module 1 has learners exploit a deliberately vulnerable local application (OWASP Juice Shop
  and a seeded-vulnerable Brewbase build) so the later controls are concrete.
- **Mechanism before tool.** SAST is explained as parsing and taint tracking before Semgrep rules; signing as keys,
  certificates and transparency logs before cosign flags.
- **Two tools per job where it matters.** Semgrep CE or Opengrep; OSV-Scanner and Trivy (Snyk optional); Trivy and
  Checkov; Gatekeeper and Kyverno; Vault and OpenBao. Learners compare outputs, which teaches that scanners disagree.
- **Freemium always paired.** SonarQube Cloud and Snyk are optional free-tier extensions next to SonarQube Community
  Build and OSV-Scanner/Trivy. No lab requires a paid plan.
- **Lab tiers.** 27 labs run locally (`local`, `local-containers`, `local-k8s`). One (C21-LAB16) uses a free public
  GitHub repository for keyless signing and attestations, because that identity flow needs a hosted OIDC issuer.
- **Theory/practice balance.** Roughly 35% explanation and 65% hands-on. Concept-only lesson: C21-L01.
- **Troubleshooting.** From module 2 on, every module has at least one lab that starts broken (C21-LAB08, LAB10,
  LAB13, LAB17, LAB21, LAB25, LAB28). Learners write a short incident note each time.

## Out of scope (and who owns it)

| Topic | Owner |
|---|---|
| Pipeline design, pipeline secrets and OIDC basics, a first security check in CI | C11 |
| Image basics, non-root, minimal bases, first image scan | C12 |
| Terraform, plan review, introductory IaC scanning and Conftest | C13 |
| Kubernetes RBAC, Pod Security Admission, NetworkPolicy mechanics | C15 |
| Cloud-native IAM services, cloud security services (GuardDuty, Defender for Cloud, Security Command Center) | C17, C18, C19 |
| Linux and Windows hardening basics; fleet hardening at scale | C02, C03, C24 |
| General incident management, on-call, postmortem practice | C22 |
| Service mesh mTLS implementation | C26 |
| Log platforms and alert rule mechanics | C25 |
| Penetration testing as a profession, malware analysis, red teaming | not covered by the curriculum |

## Currency notes

- **Semgrep (DEP-32):** "Semgrep OSS" is now Semgrep Community Edition; Semgrep-maintained rules use a restrictive
  licence; Opengrep is the fully open fork. Labs work with either engine.
- **SonarQube (DEP-33):** SonarQube Server, SonarQube Community Build, SonarQube Cloud and SonarQube for IDE are the
  current names; the free cloud plan for public projects is "SonarQube for OSS".
- **ZAP (DEP-34):** now "ZAP by Checkmarx", Apache-2.0; use `ghcr.io/zaproxy/zaproxy` images, not the old
  `owasp/zap2docker-*` images.
- **OPA (DEP-35):** Styra's commercial offerings and academy are gone; OPA itself remains a CNCF graduated project.
  Learn from openpolicyagent.org and use Regal.
- **Vault (DEP-36, DEP-09):** Vault is under the BSL; OpenBao (MPL-2.0, OpenSSF) is the open fork with a compatible
  API and the `bao` CLI. Labs work with either.
- **IaC scanners (DEP-11a, DEP-11c):** tfsec is folded into Trivy; Terrascan is archived.
- **Signing (DEP-52):** Docker Content Trust and Notary v1 shut down on 2026-12-08. Use Sigstore cosign or Notation.
- **OWASP Top 10:2025 (DEP-41):** new numbering, with Software Supply Chain Failures (A03) and Mishandling of
  Exceptional Conditions (A10) as new categories.
- **Kubernetes (DEP-03, DEP-48):** PodSecurityPolicy is gone (use Pod Security Admission plus a policy engine);
  ServiceAccount token Secrets are no longer auto-created.
- **CNCF (DEP-44):** prefer graduated and incubating projects; Falco, OPA and others are graduated.

Every lab records the exact tool versions it was written against; tool behaviour in this area changes quickly.
