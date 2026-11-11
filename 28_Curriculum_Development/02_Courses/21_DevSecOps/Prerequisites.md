# C21 DevSecOps Engineering: Prerequisites

> Draft · 2026-11-11 · Lesson IDs in other courses are given as course IDs until those syllabuses are final.

## Required prior knowledge

| You need to be able to... | Taught in | Used first in |
|---|---|---|
| Write a CI workflow that builds, tests and publishes a container image; use pipeline variables and secrets | C11 | C21-L04 |
| Explain pipeline OIDC federation to a cloud or registry | C11 | C21-L16, C21-L24 |
| Build multi-stage images, run Compose stacks, push to a registry | C12 | C21-L02, C21-L11 |
| Explain image layers, non-root users and minimal base images | C12 | C21-L11 |
| Use Git branches, history and pull requests | C09 (via C11) | C21-L04 |
| Explain HTTP methods, headers, cookies, status codes and TLS basics | C04 | C21-L02, C21-L07 |

## Recommended prior knowledge

| Knowledge | Taught in | Needed for |
|---|---|---|
| Terraform configuration, plan and plan JSON | C13 | C21-L12, C21-L18 (fixtures are provided, so you can follow without it) |
| Kubernetes Deployments, Services, RBAC, Pod Security Admission, NetworkPolicy, Helm | C15 | **Modules 6-8** (C21-L19 onward). Treat C15 as required if you plan to finish the course. |
| Reading and editing Python and JavaScript | C05 | C21-L05 (rule writing), C21-L14 (inventory script) |
| YAML and JSON syntax, `jq` | C06 | Every lab; especially C21-L18 |

## Self-assessment (10 questions)

1. In a CI workflow, how do you make a job fail when a command returns a non-zero exit code, and what common setting hides that failure?
2. What is the difference between a container image tag and a digest, and which one is immutable?
3. Why does a multi-stage Dockerfile usually produce a smaller and safer image?
4. A pipeline needs to push to a registry without a stored password. Name the mechanism and the token it exchanges.
5. What does `git log -p` show, and why does a shallow clone (`--depth 1`) limit what you can inspect?
6. An HTTP response sets a cookie with `HttpOnly` and `Secure`. What does each attribute prevent?
7. What does `terraform plan -out plan.bin` followed by `terraform show -json plan.bin` give you?
8. In Kubernetes, which object grants permissions inside one namespace, and which binds it to a ServiceAccount?
9. What does the Pod Security Admission label `pod-security.kubernetes.io/enforce=restricted` do to a pod that runs as root?
10. Write a `jq` expression that prints the `name` field of every element in a top-level JSON array.

### Answer key

1. Shell steps fail on non-zero exit by default in most CI systems; `continue-on-error: true` (GitHub Actions/Forgejo), `allow_failure` (GitLab) or `|| true` hides it.
2. A tag is a movable name; a digest (`sha256:...`) identifies exact content and is immutable.
3. Build tools and sources stay in the build stage; the final stage contains only runtime files, so fewer packages and fewer vulnerabilities.
4. OIDC federation: the CI system issues a signed OIDC ID token that is exchanged for short-lived registry or cloud credentials.
5. Every commit with its diff. A shallow clone has only the latest commit(s), so secrets in older history are invisible.
6. `HttpOnly` stops JavaScript reading the cookie (limits XSS theft); `Secure` sends it only over HTTPS.
7. A machine-readable JSON description of planned changes, which policy tools such as Conftest and Checkov can evaluate.
8. A Role grants permissions in a namespace; a RoleBinding binds it to a subject such as a ServiceAccount.
9. The pod is rejected at admission because the restricted profile requires running as non-root (among other rules).
10. `jq -r '.[].name'`

**Scoring:** 9-10 correct: start the course. 7-8: start, and read the refresher paragraphs carefully.
**Fewer than 7 correct:** if you missed 1, 4 or 5, take C11 first; if you missed 2 or 3, take C12 first; if you
missed 6, review C04 (HTTP and TLS). If you missed only 8 and 9, start the course but finish C15 before module 6.

## Hardware, software and accounts

- **Hardware:** 16 GB RAM recommended (8 GB minimum for modules 1-5), 4 CPU cores, 40 GB free disk.
- **Software:** Docker Engine or Podman with Compose v2; kind; kubectl; Helm 4; Git; Python 3; a code editor.
  Each lab pins scanner and controller versions (Gitleaks, Semgrep CE or Opengrep, SonarQube Community Build, ZAP,
  OSV-Scanner, Trivy, Grype, Syft, Checkov, cosign, OPA, Conftest, Regal, Gatekeeper, Kyverno, OpenBao or Vault,
  External Secrets Operator, Falco, kube-bench, Kubescape, DefectDojo).
- **Windows learners:** use WSL2 for all command-line work; Falco requires a Linux kernel (kind nodes inside
  Docker Desktop or WSL2 work; record the kernel version).
- **Accounts:** none required. Optional: a free GitHub account for C21-LAB16 and keyless signing; optional
  free tiers of Snyk and SonarQube Cloud for comparison steps.
- **Cost:** free.

## Skip guidance for experienced learners

| If you can already... | You may test out of | How to prove it |
|---|---|---|
| Run and tune SAST, secret and DAST scanners in CI and explain their false positives | Module 2 (keep C21-L08) | Pass the troubleshooting lab C21-LAB08 within 60 minutes |
| Operate a vulnerability management process with SLAs and exceptions | C21-L09 | Complete C21-LAB10 and pass C21-SV1 |
| Sign images with cosign and verify provenance in CI | C21-L14, C21-L15 | Pass C21-SV2 |
| Write and test Rego and Kyverno policies in production | C21-L18 to C21-L20 | Complete C21-LAB21 and pass C21-SV2 |
| Run Vault or OpenBao in production with dynamic secrets | C21-L22 | Complete C21-LAB25 |

Do not skip module 1: the threat model and seeded-vulnerable Brewbase build are used by every later lab.
