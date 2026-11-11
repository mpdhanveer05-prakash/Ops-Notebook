# 13 - DevSecOps & Security

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

DevSecOps builds security into every stage of delivery: secure design, code and dependency scanning, secrets management, image and IaC scanning, supply-chain integrity, runtime detection and compliance evidence. Every DevOps engineer needs the basics; DevSecOps engineers go deep.

## Important concepts

- Secure SDLC and threat modelling (NIST SSDF)
- OWASP Top 10 and OWASP API Security Top 10
- SAST, DAST, SCA, secret scanning, IaC and container scanning
- SBOMs (CycloneDX/SPDX), signing (Sigstore) and provenance (SLSA)
- Secrets management (Vault, cloud secret managers)
- IAM, RBAC, least privilege and Zero Trust
- Encryption, PKI, TLS and certificate lifecycle
- Policy as code (OPA, Kyverno); runtime security (Falco)
- Logging, SIEM and detection (Wazuh, Splunk, Elastic)
- Compliance frameworks: CIS Benchmarks, NIST CSF, ISO 27001

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M13-001 | [OWASP Top 10 (web application security risks)](https://top10.owasp.org/) | Standard / Framework | Beginner-Intermediate | Theoretical | Free | Stage 3-4 | The most widely referenced application-security awareness standard; expected knowledge for DevSecOps roles |
| M13-020 | [Snyk Learn](https://learn.snyk.io/) | Course / Structured Programme | Beginner-Intermediate | Combined | Free | Stage 3-4 | Free interactive security lessons from a leading developer-security vendor |
| M13-011 | [OWASP Juice Shop](https://owasp.org/projects/juice-shop) | Hands-on Lab / Platform | Beginner-Intermediate | Practical | Free | Stage 3-5 | The most popular deliberately insecure application; perfect target for pipeline security-scanning projects |
| M13-015 | [Gitleaks (secret scanning)](https://github.com/gitleaks/gitleaks) | GitHub Repository / Project | Beginner-Intermediate | Practical | Free | Stage 3-4 | Fast, widely used open-source secret scanner; simple to add to any pipeline project |
| M13-002 | [OWASP API Security Top 10](https://api-security.owasp.org/) | Standard / Framework | Intermediate | Theoretical | Free | Stage 3-4 | APIs are the main attack surface of modern platforms; this is the reference list for API risk |
| M13-012 | [PortSwigger Web Security Academy](https://portswigger.net/web-security) | Hands-on Lab / Platform | Intermediate | Practical | Free (registration required) | Stage 3-5 | Free, high-quality labs from the makers of Burp Suite; builds real understanding of what DAST tools detect |
| M13-014 | [SonarQube documentation (Server, Community Build, Cloud)](https://docs.sonarsource.com/) | Official Documentation | Intermediate | Practical | Freemium | Stage 3-5 | SonarQube is among the most-named code-quality/SAST tools in DevOps job descriptions, especially in India |
| M13-016 | [Trivy documentation](https://trivy.dev/) | Official Documentation | Intermediate | Practical | Free | Stage 3-5 | All-in-one open-source scanner that is the default choice in many DevSecOps pipelines |
| M13-003 | [OWASP Cheat Sheet Series](https://cheatsheetseries.owasp.org/) | Reference / Tool | Intermediate-Advanced | Combined | Free | Stage 3-6 | Over 100 focused cheat sheets covering exactly the topics DevSecOps engineers review daily |
| M13-010 | [Developing Secure Software (LFD121)](https://training.linuxfoundation.org/training/developing-secure-software-lfd121/) | Course / Structured Programme | Intermediate | Theoretical | Free (registration required) | Stage 4 | Free, vendor-neutral OpenSSF course covering the fundamentals every DevSecOps engineer needs |
| M13-006 | [CIS Benchmarks](https://www.cisecurity.org/cis-benchmarks) | Standard / Framework | Intermediate | Combined | Free (registration required) | Stage 4-6 | The de facto hardening standard referenced in audits and compliance frameworks |
| M13-009 | [CycloneDX SBOM standard](https://cyclonedx.org/) | Standard / Framework | Intermediate | Combined | Free | Stage 4-5 | One of the two dominant SBOM standards; SBOMs are increasingly mandated by customers and regulators |
| M13-013 | [flAWS and flAWS 2 (AWS security challenges)](http://flaws.cloud/) | Hands-on Lab / Platform | Intermediate | Practical | Free | Stage 4-5 | Free classic challenges teaching the cloud mistakes behind many real breaches |
| M13-017 | [Checkov documentation](https://www.checkov.io/) | Official Documentation | Intermediate | Practical | Free | Stage 4 | Popular open-source IaC scanner with 1,000+ built-in policies across frameworks |
| M13-018 | [Semgrep documentation](https://docs.semgrep.dev/) | Official Documentation | Intermediate | Practical | Freemium | Stage 4 | Lightweight, developer-friendly SAST engine; writing custom rules is a valued DevSecOps skill |
| M13-019 | [ZAP (Zed Attack Proxy) documentation](https://www.zaproxy.org/docs/) | Official Documentation | Intermediate | Practical | Free | Stage 4-5 | The most widely used free DAST tool; its Docker-packaged scans make pipeline DAST straightforward |
| M13-021 | [OWASP Dependency-Check](https://owasp.org/projects/dependency-check) | Official Documentation | Intermediate | Practical | Free | Stage 4 | Long-standing free SCA tool with Maven, Gradle, Jenkins and CLI integrations common in enterprise pipelines |
| M13-024 | [Kyverno documentation and policy library](https://kyverno.io/docs/) | Official Documentation | Intermediate | Practical | Free | Stage 4-5 | YAML-based policy engine that is easier to adopt than Rego; widely used in platform guardrails |
| M13-026 | [Wazuh documentation (open-source SIEM/XDR)](https://documentation.wazuh.com/current/) | Official Documentation | Intermediate | Practical | Free | Stage 4-5 | Free, full-featured SIEM/XDR suitable for home labs and portfolio security-monitoring projects |
| M13-004 | [NIST Secure Software Development Framework (SSDF, SP 800-218)](https://csrc.nist.gov/projects/ssdf) | Standard / Framework | Intermediate-Advanced | Theoretical | Free | Stage 4-6 | Referenced by government procurement and enterprise security programmes; the backbone of secure SDLC |
| M13-005 | [NIST SP 800-207: Zero Trust Architecture](https://csrc.nist.gov/pubs/sp/800/207/final) | Research Paper / Whitepaper | Intermediate-Advanced | Theoretical | Free | Stage 4-6 | The authoritative definition of Zero Trust architecture used by governments and vendors alike |
| M13-025 | [Everything you should know about certificates and PKI but are too afraid to ask](https://smallstep.com/blog/everything-pki/) | Engineering Blog / Case Study | Intermediate-Advanced | Theoretical | Free | Stage 4-5 | The clearest long-form free explanation of PKI for engineers who run internal CAs and mTLS |
| M13-023 | [HashiCorp Vault documentation and tutorials](https://developer.hashicorp.com/vault/docs) | Official Documentation | Intermediate-Advanced | Combined | Free | Stage 4-5 | The most widely recognised secrets-management platform in job descriptions |
| M13-007 | [SLSA: Supply-chain Levels for Software Artifacts](https://slsa.dev/) | Standard / Framework | Intermediate-Advanced | Theoretical | Free | Stage 5-6 | The emerging industry framework for supply-chain integrity, adopted by GitHub, Google and others |
| M13-008 | [Sigstore documentation (cosign, Fulcio, Rekor)](https://docs.sigstore.dev/) | Official Documentation | Intermediate-Advanced | Practical | Free | Stage 5 | Standard open-source signing toolchain used by Kubernetes, npm and PyPI |
| M13-022 | [Falco documentation](https://falco.org/docs/) | Official Documentation | Intermediate-Advanced | Practical | Free | Stage 5 | The CNCF-graduated standard for cloud-native runtime threat detection |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M03-005 | [Cloudflare Learning Center](https://www.cloudflare.com/learning/) | Tutorial / Guide | Beginner | Free |
| M05-004 | [GitHub Docs](https://docs.github.com/en) | Official Documentation | Beginner-Intermediate | Free |
| M05-006 | [GitLab Docs](https://docs.gitlab.com/) | Official Documentation | Beginner-Intermediate | Free |
| M14-010 | [Splunk free training (Splunk Education)](https://www.splunk.com/en_us/training/free-courses/overview.html) | Course / Structured Programme | Beginner-Intermediate | Free (registration required) |
| M03-007 | [The Illustrated TLS 1.3 Connection](https://tls13.xargs.org/) | Tutorial / Guide | Intermediate | Free |
| M07-006 | [OWASP Docker Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Docker_Security_Cheat_Sheet.html) | Reference / Tool | Intermediate | Free |
| M03-011 | [nftables wiki (Linux firewalling)](https://wiki.nftables.org/) | Official Documentation | Intermediate | Free |
| M14-007 | [Elastic documentation (Elasticsearch, Kibana, Elastic Stack)](https://www.elastic.co/docs) | Official Documentation | Intermediate | Freemium |
| M14-008 | [OpenSearch documentation](https://docs.opensearch.org/latest/) | Official Documentation | Intermediate | Free |
| M07-004 | [Docker: Building best practices](https://docs.docker.com/build/building/best-practices/) | Official Documentation | Intermediate | Free |
| M08-018 | [Kubernetes Security Checklist (with Pod Security Standards)](https://kubernetes.io/docs/concepts/security/security-checklist/) | Official Documentation | Intermediate | Free |
| M06-010 | [OWASP Top 10 CI/CD Security Risks](https://owasp.org/projects/top-10-cicd-security-risks) | Standard / Framework | Intermediate-Advanced | Free |
| M09-015 | [Open Policy Agent (OPA) documentation](https://www.openpolicyagent.org/docs/) | Official Documentation | Intermediate-Advanced | Free |
| M06-011 | [GitHub Actions: Secure use reference (security hardening)](https://docs.github.com/en/actions/reference/security/secure-use) | Official Documentation | Intermediate-Advanced | Free |
| M20-006 | [Prowler (open-source cloud security auditing)](https://github.com/prowler-cloud/prowler) | GitHub Repository / Project | Intermediate | Free |
| M24-002 | [The Cloudflare Blog (incl. detailed outage postmortems)](https://blog.cloudflare.com/) | Engineering Blog / Case Study | Intermediate-Advanced | Free |
| M08-017 | [Kubernetes Goat](https://github.com/madhuakula/kubernetes-goat) | Hands-on Lab / Platform | Intermediate-Advanced | Free |
| M15-003 | [Building Secure and Reliable Systems](https://google.github.io/building-secure-and-reliable-systems/raw/toc.html) | Book | Advanced | Free |

**Coverage:** 14 theoretical · 18 practical · 12 combined; 27 official docs/standards; 16 with hands-on practice.

## Practical exercises

1. Add Gitleaks, Semgrep, Trivy and Checkov to a CI pipeline and fail on high-severity findings
2. Run a ZAP baseline scan against OWASP Juice Shop in CI
3. Generate an SBOM, sign the image with cosign and verify it before deploy
4. Enforce 'signed images only' and 'no privileged pods' with Kyverno
5. Complete 10 PortSwigger Web Security Academy labs
6. Deploy Wazuh and ingest logs from a Linux VM

## Related projects

- **I6 - Secure CI/CD pipeline (DevSecOps)** (Intermediate) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#i6)
- **A4 - End-to-end DevSecOps / software supply-chain security** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a4)

## Career relevance

Core for DevSecOps; pipeline security and IAM basics are expected of all DevOps/Cloud engineers.

## Core vs optional

Mandatory for all: secrets handling, IAM least privilege, dependency and image scanning. DevSecOps specialisation: SAST/DAST tuning, supply chain, policy as code, SIEM, compliance.

## Outdated-tutorial warnings

If a tutorial predates these changes, adjust accordingly (full list: [Deprecated_And_Changed_Technologies.md](../00_Master_Research/Deprecated_And_Changed_Technologies.md)):

- **tfsec** (Replaced, 2023): Use trivy config DIR (migration guide maps flags, e.g. --tf-vars-file -> --tf-vars); alternatives: Checkov, KICS.
- **Terrascan (Tenable)** (Archived, 2025-11-20): Trivy config scanning, Checkov, KICS, or OPA/Conftest policies.
- **Semgrep OSS -> Semgrep Community Edition / Opengrep** (Licence change, 2024-12-13; rules grace period to 2025-01-31): Semgrep CE remains free for internal use; Opengrep for a fully open engine and rules.
- **SonarCloud / SonarQube / SonarLint naming** (Renamed, 2024-10-29 onward): Use the new names; functionality was not changed by the rename (sonarcloud.io domain kept at announcement time).
- **OWASP ZAP -> ZAP by Checkmarx** (Renamed, 2024-09-24 (Checkmarx); 2023-08-01 (left OWASP)): Use ghcr.io/zaproxy/zaproxy:stable (see zaproxy.org/download/#docker) and the official zaproxy GitHub Actions.
- **Styra / Open Policy Agent (OPA) / Styra Academy** (Changed, 2025-08-20): Learn OPA/Rego from openpolicyagent.org docs and the Rego Playground (play.openpolicyagent.org, still resolving); use Regal; Kyverno or Gatekeeper for Kubernetes policy.
- **OWASP Top 10:2025** (Changed, Final 2025 edition published (secondary sources: January 2026)): Map DevSecOps controls and training to the 2025 numbering.
- **Docker Content Trust (DCT) / Notary v1** (Deprecated, 2026-12-08 (full shutdown)): Sign images with Sigstore Cosign or Notation; enforce with Kyverno or Ratify + Gatekeeper; pin images by digest; consider Docker Hardened Images (signed, with SBOMs).
- **Let's Encrypt service changes** (Changed, 2025-05-07; 2025-06-04; 2026-05-13; 2027-02-10; 2028-02-16): Fully automate renewal (ACME clients with ARI support, cert-manager, Caddy); monitor expiry yourself; do not hardcode 60-day renewal intervals.
