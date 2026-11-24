---
id: C19-L12
title: "Artifact Registry and Cloud Build"
course: C19
module: C19-M4
lesson_number: 12
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Before you can deploy a container to Cloud Run or GKE, it needs to live in a registry. Before it reaches the registry, it needs to be built and scanned. This lesson establishes Brewbase's CI/CD foundation: Artifact Registry as the central store for container images and other artifacts, and Cloud Build as the managed build service that transforms source code into versioned, scanned images.

## 2. Prerequisites

- C19-L02 completed: IAM and service accounts
- Familiarity with Docker and container images (C17 or equivalent)
- C19-L09 completed: Cloud Storage (Cloud Build uses GCS for staging)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create an Artifact Registry Docker repository and push an image to it
2. Write a Cloud Build `cloudbuild.yaml` to build, tag, scan, and push a container image
3. Configure a Cloud Build trigger on a GitHub repository branch
4. Use Binary Authorization to require vulnerability scan results before deployment
5. Grant Cloud Run and GKE the minimum IAM to pull from Artifact Registry

## 4. Conceptual explanation

### Artifact Registry vs Container Registry

**Artifact Registry** (AR) replaced Container Registry (GCR) as the recommended artifact store in 2023. Key differences:

| Feature | Artifact Registry | Container Registry |
|---|---|---|
| Supported formats | Docker, Helm, Maven, npm, Python, APT, YUM | Docker only |
| Repository granularity | Per-repository IAM | Per-bucket IAM via Cloud Storage |
| Vulnerability scanning | Integrated on push | Available via Container Analysis |
| Regional or multi-regional | Yes | Per-bucket only |

Always use Artifact Registry for new projects. GCR is deprecated.

### Artifact Registry repository types

- **Docker** — container images for Cloud Run, GKE, Cloud Build
- **Maven / Gradle** — Java artifact management
- **npm** — Node.js packages
- **Python** — pip-compatible packages
- **Helm** — Kubernetes chart repositories
- **APT / YUM** — OS packages

### Cloud Build

Cloud Build executes build steps defined in `cloudbuild.yaml` on managed VMs. Each step is a Docker container that runs a command. Steps execute sequentially by default; `waitFor: ['-']` runs steps in parallel.

```yaml
# cloudbuild.yaml
steps:
  - name: 'gcr.io/cloud-builders/docker'
    args: ['build', '-t', '$_IMAGE_TAG', '.']
  - name: 'gcr.io/cloud-builders/docker'
    args: ['push', '$_IMAGE_TAG']
images:
  - '$_IMAGE_TAG'
substitutions:
  _IMAGE_TAG: 'us-central1-docker.pkg.dev/$PROJECT_ID/brewbase/api:$SHORT_SHA'
```

Built-in substitutions: `$PROJECT_ID`, `$BUILD_ID`, `$SHORT_SHA`, `$BRANCH_NAME`, `$REPO_NAME`.

**Service account:** Cloud Build uses the Cloud Build service account (`PROJECT_NUMBER@cloudbuild.gserviceaccount.com`) by default. Grant it the minimum required roles: `Artifact Registry Writer`, `Cloud Run Developer` (if deploying).

### Vulnerability scanning

Artifact Registry integrates with **Container Analysis** to scan images on push. Scan results surface in the `CRITICAL`, `HIGH`, `MEDIUM`, `LOW` vulnerability categories. Cloud Build can break a build if critical vulnerabilities are found:

```yaml
  - name: 'gcr.io/cloud-builders/gcloud'
    args:
      - 'artifacts'
      - 'docker'
      - 'images'
      - 'describe'
      - '$_IMAGE_TAG'
      - '--show-package-vulnerability'
      - '--format=value(vulnerabilities_summary.CRITICAL)'
    id: check-vulns
```

### Binary Authorization

**Binary Authorization** (Binauthz) enforces that only images that satisfy a policy can be deployed to Cloud Run or GKE. A typical policy requires an **attestation** from an authorised Cloud KMS signing key, which the CI/CD pipeline creates after a vulnerability scan passes.

## 5. Architecture and working principles

```mermaid
%% Cloud Build → Artifact Registry → Cloud Run pipeline
graph LR
    GH[GitHub push\nto main] -->|trigger| CB[Cloud Build\ncloudbuild.yaml]
    CB -->|docker build| IMAGE[Container image]
    CB -->|docker push| AR[Artifact Registry\nus-central1-docker.pkg.dev\n/brewbase/api]
    AR -->|on push| SCAN[Container Analysis\nvulnerability scan]
    SCAN -->|CRITICAL=0| ATTEST[Binary Authorization\nattestation]
    ATTEST -->|allows deploy| CR[Cloud Run\nbrewbase-api service]
    ATTEST -->|allows deploy| GKE[GKE cluster]

    style CB fill:#4285f4,color:#fff
    style AR fill:#34a853,color:#fff
    style SCAN fill:#fbbc04
```

## 6. Real-world engineering examples

**The 2 AM CVE alert:** A team shipped a container built on `node:18` without scanning. A critical CVE in the base image was disclosed a week later. Without vulnerability scanning on push, they had no inventory of which images contained the vulnerable package. After enabling Container Analysis, they set up Pub/Sub notifications on new CRITICAL findings — the next critical CVE triggered a Slack alert within 10 minutes of the image being pushed.

**The secret in the build log:** A developer passed a database password as a Cloud Build substitution variable (`--substitutions _DB_PASS=hunter2`). Cloud Build logs are readable by anyone with `logging.logEntries.list` on the project. The substitution value appeared in the log. Secret Manager integration avoids this: `gcloud secrets versions access latest --secret=db-password` inside a build step uses the Cloud Build SA's credential and the secret value is not echoed to the log.

**The registry pull failure on GKE:** A GKE cluster tried to pull an image from Artifact Registry and received `ImagePullBackOff`. The Kubernetes node service account had `roles/artifactregistry.reader` on the project, but the image was in a repository in a different project. Cross-project Artifact Registry access requires the grant on the repository resource, not just the project.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)
REGION=us-central1
AR_REPO="$REGION-docker.pkg.dev/$PROJECT/brewbase"

# --- Enable APIs ---
gcloud services enable \
  artifactregistry.googleapis.com \
  cloudbuild.googleapis.com \
  containeranalysis.googleapis.com \
  --project="$PROJECT"

# --- Create Artifact Registry Docker repository ---
gcloud artifacts repositories create brewbase \
  --repository-format=docker \
  --location="$REGION" \
  --description="Brewbase container images" \
  --project="$PROJECT"

# Configure Docker auth
gcloud auth configure-docker "$REGION-docker.pkg.dev"

# --- Build and push a simple image ---
mkdir -p /tmp/brewbase-app
cat > /tmp/brewbase-app/Dockerfile <<'EOF'
FROM debian:12-slim
RUN apt-get update -qq && apt-get install -y python3 --no-install-recommends && rm -rf /var/lib/apt/lists/*
COPY server.py /opt/server.py
CMD ["python3", "/opt/server.py"]
EOF

cat > /tmp/brewbase-app/server.py <<'EOF'
import http.server, socket
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200); self.end_headers()
        self.wfile.write(f"host={socket.gethostname()}".encode())
    def log_message(self, *a): pass
http.server.HTTPServer(("", 8080), H).serve_forever()
EOF

# Build via Cloud Build (no local Docker required)
cat > /tmp/brewbase-app/cloudbuild.yaml <<EOF
steps:
  - name: 'gcr.io/cloud-builders/docker'
    args: ['build', '-t', '$AR_REPO/api:latest', '.']
  - name: 'gcr.io/cloud-builders/docker'
    args: ['push', '$AR_REPO/api:latest']
images:
  - '$AR_REPO/api:latest'
EOF

gcloud builds submit /tmp/brewbase-app \
  --config=/tmp/brewbase-app/cloudbuild.yaml \
  --project="$PROJECT"

# --- List images in Artifact Registry ---
gcloud artifacts docker images list "$AR_REPO/api" \
  --include-tags \
  --project="$PROJECT"

# --- Check vulnerability scan results ---
gcloud artifacts docker images describe "$AR_REPO/api:latest" \
  --show-package-vulnerability \
  --project="$PROJECT" \
  --format="value(vulnerabilities_summary)"

# --- Grant Cloud Run SA pull access ---
gcloud artifacts repositories add-iam-policy-binding brewbase \
  --location="$REGION" \
  --member="serviceAccount:brewbase-app@$PROJECT.iam.gserviceaccount.com" \
  --role="roles/artifactregistry.reader" \
  --project="$PROJECT"

# --- Create a build trigger (requires GitHub connection) ---
# gcloud builds triggers create github \
#   --repo-name=brewbase \
#   --repo-owner=YOUR_GITHUB_ORG \
#   --branch-pattern="^main$" \
#   --build-config=cloudbuild.yaml \
#   --project="$PROJECT"

# --- Cleanup ---
# gcloud artifacts docker images delete "$AR_REPO/api:latest" --quiet
# gcloud artifacts repositories delete brewbase --location="$REGION" --quiet
```

## 8. Hands-on lab

See [labs/LAB12_Build_scan_and_push_a_Brewbase_image/README.md](../labs/LAB12_Build_scan_and_push_a_Brewbase_image/README.md).

**Goal:** Create an Artifact Registry Docker repository; write a `cloudbuild.yaml` that builds the Brewbase API image, pushes it, and fails the build if any CRITICAL vulnerabilities are found; run a Cloud Build manually; verify the image and scan results.

**Success criteria:**
- `gcloud artifacts docker images list` shows the pushed image with a digest
- `gcloud artifacts docker images describe --show-package-vulnerability` shows scan results
- Cloud Build log shows all steps completed (`SUCCESS`)
- Image repository deleted at lab end

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Docker not configured for AR region | `denied: Unauthenticated request` | Run `gcloud auth configure-docker REGION-docker.pkg.dev` |
| Wrong image tag format | `The image name is incorrect` | Tag must be `REGION-docker.pkg.dev/PROJECT/REPO/IMAGE:TAG` |
| Cloud Build SA missing AR Writer | `denied: Permission "artifactregistry.repositories.uploadArtifacts" denied` | Grant `roles/artifactregistry.writer` to the Cloud Build SA |
| Vulnerability scan not triggered | Scan results empty | Container Analysis must be enabled; push triggers an asynchronous scan; wait 2–3 minutes |
| Secrets in substitutions | Secret visible in Cloud Build log | Use `gcloud secrets versions access` inside a build step, not substitutions |

## 10. Best practices

1. **Use Artifact Registry, not GCR** — GCR is deprecated; AR supports more formats and has per-repository IAM.
2. **Tag images with git SHA, not `latest`** — `latest` is mutable and breaks reproducibility; use `$SHORT_SHA` from Cloud Build.
3. **Fail builds on CRITICAL vulnerabilities** — scan on push and add a step that breaks the build if `vulnerabilities_summary.CRITICAL > 0`.
4. **Never store secrets in `cloudbuild.yaml` or substitutions** — use Secret Manager with the `secretEnv` option.
5. **Grant `artifactregistry.reader` on the repository, not the project** — least-privilege principle; the SA needs access to one repo, not all repos.
6. **Keep base images small** — `debian:12-slim` or `gcr.io/distroless/base` reduce attack surface and scan finding count.

## 11. Knowledge check

1. Artifact Registry replaced Container Registry because:
   a) Container Registry will be shut down immediately
   b) Artifact Registry supports multiple artifact formats (Docker, Maven, npm, Helm, Python) and per-repository IAM, while GCR supported Docker only
   c) Artifact Registry is cheaper for all use cases
   d) Container Registry does not support vulnerability scanning

2. Cloud Build substitutions:
   a) Are a secure way to pass secrets to build steps
   b) Replace variables in `cloudbuild.yaml` at build time and appear in Cloud Build logs
   c) Are encrypted at rest and never visible in logs
   d) Can only be numbers, not strings

3. The Container Analysis vulnerability scan on Artifact Registry:
   a) Runs synchronously during `docker push` and blocks the push if vulnerabilities are found
   b) Runs asynchronously after the image is pushed; results are available within minutes
   c) Must be triggered manually via `gcloud` for each image
   d) Requires the Cloud Build SA to have `roles/containeranalysis.admin`

4. To allow a Cloud Run service to pull images from Artifact Registry, you should:
   a) Grant `roles/owner` to the Cloud Run service account
   b) Grant `roles/artifactregistry.reader` to the Cloud Run service account on the specific repository
   c) Make the Artifact Registry repository public
   d) Download the image to Cloud Storage first

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Add a Cloud Build step that runs `gcloud container images scan` and breaks the build if any CRITICAL vulnerabilities are found. Modify the base image to introduce a known vulnerable package and verify the build fails.
2. Configure `secretEnv` in `cloudbuild.yaml` to inject a Secret Manager secret into a build step as an environment variable. Verify the secret value is not visible in the Cloud Build log.
3. Create a Helm chart repository in Artifact Registry and push a simple Brewbase Helm chart. Configure a GKE cluster to pull charts from this repository.

## 13. Lesson summary

Artifact Registry is the managed artifact store for Google Cloud, replacing deprecated Container Registry. Create Docker repositories regionally; tag images with git SHA for reproducibility. Cloud Build executes `cloudbuild.yaml` steps on managed VMs; use the Cloud Build service account with `roles/artifactregistry.writer` for push access. Container Analysis scans images on push asynchronously — build steps can break a pipeline on CRITICAL findings. Grant `roles/artifactregistry.reader` on the repository to Cloud Run and GKE service accounts. Store secrets in Secret Manager, not in substitutions.

## 14. Further learning

- [Artifact Registry documentation](https://cloud.google.com/artifact-registry/docs) — repository types, IAM, and format guides
- [Cloud Build configuration reference](https://cloud.google.com/build/docs/build-config-file-schema) — step, substitution, and timeout options
- [Container Analysis and vulnerability scanning](https://cloud.google.com/container-analysis/docs) — scanning triggers and result formats
- [Binary Authorization](https://cloud.google.com/binary-authorization/docs) — policy enforcement for Cloud Run and GKE
- [Cloud Build secrets management](https://cloud.google.com/build/docs/securing-builds/use-secrets) — `secretEnv` and Secret Manager integration
