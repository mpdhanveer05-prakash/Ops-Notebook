# 06 - Build & CI/CD

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

Continuous integration and delivery turn code into safe, repeatable releases. Learn one CI system deeply (GitHub Actions or GitLab CI for product companies; Jenkins and Azure DevOps remain common in enterprises and Indian IT services), artifact management, deployment strategies and pipeline security.

## Important concepts

- CI vs continuous delivery vs continuous deployment
- Pipeline stages: build, test, scan, package, deploy
- Runners/agents, caching, artifacts and environments
- Secrets handling and OIDC to cloud providers
- Artifact repositories and container registries
- Deployment strategies: rolling, blue-green, canary, feature flags
- Progressive delivery and automated rollback
- Pipeline security (OWASP CI/CD Top 10, pinned actions, least privilege)
- Release management and versioning
- Troubleshooting failed pipelines

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M06-005 | [Continuous Integration (Martin Fowler)](https://martinfowler.com/articles/continuousIntegration.html) | Tutorial / Guide | Beginner | Theoretical | Free | Stage 2 | The canonical article on CI, substantially revised in 2024 and still the clearest definition |
| M06-006 | [BlueGreenDeployment and CanaryRelease (Martin Fowler bliki)](https://martinfowler.com/bliki/BlueGreenDeployment.html) | Tutorial / Guide | Beginner-Intermediate | Theoretical | Free | Stage 2-3 | Short definitive explanations of two release patterns asked about in nearly every DevOps interview |
| M06-001 | [GitHub Actions documentation](https://docs.github.com/en/actions) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 2-5 | Official docs for the CI/CD system most often named in modern DevOps job descriptions |
| M06-002 | [GitLab CI/CD documentation](https://docs.gitlab.com/ci/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 2-5 | Official docs for a CI/CD platform common in enterprises, IT services and self-hosted environments |
| M06-003 | [Jenkins User Documentation (Pipeline)](https://www.jenkins.io/doc/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 2-5 | Jenkins remains one of the most requested CI tools in Indian IT services and enterprise job descriptions |
| M06-004 | [Azure Pipelines documentation](https://learn.microsoft.com/en-us/azure/devops/pipelines/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 2-5 | Azure DevOps is heavily used across enterprises and Indian IT services; these are the authoritative docs |
| M06-012 | [Jenkins Zero to Hero (Abhishek Veeramalla)](https://github.com/iam-veeramalla/Jenkins-Zero-To-Hero) | GitHub Repository / Project | Beginner-Intermediate | Practical | Free | Stage 3-5 | Very popular free community project in India with companion YouTube videos; mirrors common interview projects |
| M06-008 | [Sonatype Nexus Repository documentation](https://help.sonatype.com/en/sonatype-nexus-repository.html) | Official Documentation | Intermediate | Combined | Freemium | Stage 3-4 | Nexus appears frequently in enterprise and IT-services DevOps job descriptions |
| M06-009 | [JFrog Artifactory documentation](https://docs.jfrog.com/artifactory/docs/getting-started) | Official Documentation | Intermediate | Combined | Freemium | Stage 3-4 | Common enterprise artifact manager named in many senior DevOps job descriptions |
| M06-010 | [OWASP Top 10 CI/CD Security Risks](https://owasp.org/projects/top-10-cicd-security-risks) | Standard / Framework | Intermediate-Advanced | Theoretical | Free | Stage 4-5 | The reference framework for pipeline security, increasingly expected of DevSecOps and platform engineers |
| M06-007 | [Argo Rollouts documentation](https://argo-rollouts.readthedocs.io/en/stable/) | Official Documentation | Intermediate-Advanced | Combined | Free | Stage 4-5 | The most widely used Kubernetes progressive-delivery controller; turns deployment theory into practice |
| M06-011 | [GitHub Actions: Secure use reference (security hardening)](https://docs.github.com/en/actions/reference/security/secure-use) | Official Documentation | Intermediate-Advanced | Practical | Free | Stage 4-5 | Official guidance that prevents the most common real-world CI supply-chain compromises |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M01-006 | [Atlassian DevOps Guide](https://www.atlassian.com/devops) | Tutorial / Guide | Beginner | Free |
| M05-005 | [GitHub Learn (incl. GitHub Skills interactive courses)](https://learn.github.com/skills) | Hands-on Lab / Platform | Beginner | Free (registration required) |
| M04-011 | [Postman Learning Center](https://learning.postman.com/) | Official Documentation | Beginner | Free |
| M01-007 | [The Twelve-Factor App](https://12factor.net/) | Standard / Framework | Beginner-Intermediate | Free |
| M03-010 | [NGINX documentation](https://nginx.org/en/docs/) | Official Documentation | Beginner-Intermediate | Free |
| M05-004 | [GitHub Docs](https://docs.github.com/en) | Official Documentation | Beginner-Intermediate | Free |
| M05-006 | [GitLab Docs](https://docs.gitlab.com/) | Official Documentation | Beginner-Intermediate | Free |
| M05-008 | [Bitbucket Cloud documentation](https://support.atlassian.com/bitbucket-cloud/) | Official Documentation | Beginner-Intermediate | Free |
| M11-007 | [Azure DevOps documentation](https://learn.microsoft.com/en-us/azure/devops/) | Official Documentation | Beginner-Intermediate | Freemium |
| M02-008 | [ShellCheck (shell script linter)](https://www.shellcheck.net/) | Reference / Tool | Beginner-Intermediate | Free |
| M13-015 | [Gitleaks (secret scanning)](https://github.com/gitleaks/gitleaks) | GitHub Repository / Project | Beginner-Intermediate | Free |
| M05-007 | [Trunk Based Development](https://trunkbaseddevelopment.com/) | Standard / Framework | Intermediate | Free |
| M13-014 | [SonarQube documentation (Server, Community Build, Cloud)](https://docs.sonarsource.com/) | Official Documentation | Intermediate | Freemium |
| M20-001 | [DORA capabilities catalog and metrics](https://dora.dev/capabilities/) | Standard / Framework | Intermediate | Free |
| M13-009 | [CycloneDX SBOM standard](https://cyclonedx.org/) | Standard / Framework | Intermediate | Free |
| M13-019 | [ZAP (Zed Attack Proxy) documentation](https://www.zaproxy.org/docs/) | Official Documentation | Intermediate | Free |
| M13-021 | [OWASP Dependency-Check](https://owasp.org/projects/dependency-check) | Official Documentation | Intermediate | Free |
| M13-007 | [SLSA: Supply-chain Levels for Software Artifacts](https://slsa.dev/) | Standard / Framework | Intermediate-Advanced | Free |
| M24-004 | [The GitHub Blog: Engineering](https://github.blog/engineering/) | Engineering Blog / Case Study | Intermediate-Advanced | Free |
| M13-008 | [Sigstore documentation (cosign, Fulcio, Rekor)](https://docs.sigstore.dev/) | Official Documentation | Intermediate-Advanced | Free |

**Coverage:** 9 theoretical · 9 practical · 14 combined; 24 official docs/standards; 7 with hands-on practice.

## Practical exercises

1. Build a GitHub Actions workflow: lint, test, build image, push to GHCR on tag
2. Recreate the same pipeline in GitLab CI or Jenkins (Jenkinsfile)
3. Add OIDC authentication to AWS/Azure/GCP instead of static keys
4. Implement a canary rollout with Argo Rollouts on kind
5. Harden a workflow: minimal GITHUB_TOKEN permissions, SHA-pinned actions

## Related projects

- **B4 - First CI pipeline** (Beginner) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#b4)
- **I1 - Complete CI/CD pipeline to production-like deployment** (Intermediate) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#i1)
- **I6 - Secure CI/CD pipeline (DevSecOps)** (Intermediate) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#i6)

## Career relevance

Core for DevOps, Cloud DevOps and DevSecOps; Platform engineers build reusable pipeline templates; SREs own release safety.

## Core vs optional

Mandatory: one CI tool deeply, Docker image pipelines, deployment strategies. Optional: second CI tool, Nexus/Artifactory administration, progressive delivery (Argo Rollouts).

## Outdated-tutorial warnings

If a tutorial predates these changes, adjust accordingly (full list: [Deprecated_And_Changed_Technologies.md](../00_Master_Research/Deprecated_And_Changed_Technologies.md)):

- **Weaveworks (Flux, Weave GitOps, Weave Net)** (Shut down, 2024-02): Use Flux (fluxcd.io) or Argo CD for GitOps; replace Weave Net with a maintained CNI such as Cilium, Calico or Flannel.
- **AWS CodeCommit** (Still active, 2025-11-24 (GA restored)): No migration needed; CodeCommit can be used again. GitHub/GitLab remain the mainstream choice.
- **GitHub Actions JavaScript runtimes and workflow commands** (Deprecated, Node 16 removed 2024-11-12; Node 20 removed 2026-09-23): Use current major versions of actions, write outputs with echo name=value >> $GITHUB_OUTPUT and state with $GITHUB_STATE, and keep self-hosted runners updated.
- **Jenkins Java requirements** (Changed, Java 21+ required from weekly 2.545 and LTS 2.555.1 (Apr 2026)): Install Java 21 or 25 (e.g. Temurin) and use jdk21 Jenkins images.
- **GitHub Actions artifact/cache actions and Ubuntu 20.04 runner** (Retired, 2025-01-30 (artifacts v3); 2025-03-01 (cache v1-v2); 2025-04-15 (ubuntu-20.04)): Use upload-artifact/download-artifact v4+, actions/cache v4+, and runs-on ubuntu-24.04 or ubuntu-latest.
- **Docker Hub Automated Builds and other retired Docker features** (Deprecated, 2027-04-01 (Automated Builds removal)): Build and push images from CI (e.g. GitHub Actions docker/build-push-action, GitLab CI).
- **AWS CodeStar** (Retired, 2024-07-31): Use CodePipeline/CodeBuild directly or GitHub Actions/GitLab CI.
- **Atlassian Server products (Jira, Confluence, Bitbucket Server)** (Retired, 2024-02-15): Atlassian Cloud or Data Center editions, or GitLab/GitHub for SCM and CI.
