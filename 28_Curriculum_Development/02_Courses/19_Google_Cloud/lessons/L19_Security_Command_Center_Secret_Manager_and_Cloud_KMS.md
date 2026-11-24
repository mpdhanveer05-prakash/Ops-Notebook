---
id: C19-L19
title: "Security Command Center, Secret Manager and Cloud KMS"
course: C19
module: C19-M5
lesson_number: 19
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Security in Google Cloud is not an afterthought — it is built into the platform. This lesson covers three security services that work at different layers: **Security Command Center (SCC)** provides a unified view of security findings across the entire Google Cloud environment; **Secret Manager** stores and manages sensitive configuration values (passwords, API keys, certificates) with versioning, rotation, and audit logs; **Cloud KMS** manages cryptographic keys for encryption, decryption, and signing. For Brewbase, these three services form the security backbone for secrets, encryption, and posture management.

## 2. Prerequisites

- C19-L02 completed: IAM and service accounts
- C19-L03 completed: Org policies and audit logs
- C19-L10 completed: Cloud SQL (target of some Secret Manager secrets)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Navigate Security Command Center and triage findings by severity
2. Create a Secret Manager secret with rotation and versioning; inject it into Cloud Run and GKE
3. Configure automatic secret rotation with a Pub/Sub notification trigger
4. Create a Cloud KMS key ring and key; use CMEK (Customer-Managed Encryption Keys) on a Cloud Storage bucket
5. Explain envelope encryption and why CMEK does not protect against a compromised Google Cloud account

## 4. Conceptual explanation

### Security Command Center (SCC)

SCC aggregates security findings from multiple sources:

| Source | What it detects |
|---|---|
| **Security Health Analytics** | Misconfigurations: public buckets, exposed VMs, missing audit logs, overly permissive IAM |
| **Event Threat Detection** | Active threats: brute force, cryptomining, data exfiltration, IAM anomalies |
| **Container Threat Detection** | Kubernetes-specific attacks: container escapes, privilege escalation |
| **Web Security Scanner** | OWASP vulnerabilities on public web applications |
| **Third-party integrations** | Findings from SIEM and security tools |

Findings have severity: **CRITICAL**, **HIGH**, **MEDIUM**, **LOW**, **INFORMATIONAL**. SCC Standard tier is free; Premium tier adds Event Threat Detection, Container Threat Detection, and compliance reports.

### Secret Manager

Secret Manager stores secrets as versioned byte strings. Features:

- **Versioning** — secrets have multiple versions; active versions can be accessed; old versions can be disabled or destroyed
- **IAM** — `roles/secretmanager.secretAccessor` for reading; `roles/secretmanager.admin` for management
- **Automatic rotation** — Pub/Sub notification at a configurable rotation period; a Cloud Run function rotates the secret and updates the application
- **Regional secrets** — data stored in a specific region for compliance

**Accessing a secret from code:**
```python
from google.cloud import secretmanager
client = secretmanager.SecretManagerServiceClient()
response = client.access_secret_version(
    name=f"projects/{project}/secrets/brewbase-db-password/versions/latest"
)
password = response.payload.data.decode("utf-8")
```

### Cloud KMS and envelope encryption

**Cloud KMS** manages cryptographic keys:
- **Key rings** — logical groupings of keys in a region
- **Keys** — versioned symmetric (AES-256) or asymmetric (RSA, EC) keys
- **Operations** — encrypt, decrypt, sign, verify MAC

**Envelope encryption:**
1. Application generates a data encryption key (DEK) locally
2. Cloud KMS wraps the DEK using the key encryption key (KEK) stored in KMS
3. The encrypted DEK is stored alongside the ciphertext
4. To decrypt: Cloud KMS unwraps the DEK; the application uses the DEK to decrypt

**CMEK (Customer-Managed Encryption Keys):** Google Cloud services (Cloud Storage, BigQuery, Pub/Sub) support CMEK — using your KMS key to encrypt data instead of Google's default keys. This gives you control over key lifecycle (rotation, disabling, deletion) but does not protect against a compromised Google Cloud account that has KMS decrypt permissions.

### Why CMEK has limits

CMEK means: "even Google's infrastructure cannot decrypt your data without calling your key." But if an attacker compromises your Google Cloud project and has `cloudkms.cryptoKeyVersions.useToDecrypt`, they can decrypt. CMEK protects against Google employees accessing data without authorisation, and ensures data is unreadable if you revoke the key — but it is not a substitute for IAM.

## 5. Architecture and working principles

```mermaid
%% Secret Manager and KMS for Brewbase
graph TD
    APP[Cloud Run / GKE pod] -->|read| SM[Secret Manager\nbrewbase-db-password\nbrewbase-jwt-secret]
    SM -->|audit log| CL[Cloud Logging]

    ROTATION[Cloud Scheduler\nRotation trigger] -->|Pub/Sub| ROT_FN[Cloud Run function\nrotate-db-password]
    ROT_FN -->|addVersion + setDefault| SM
    ROT_FN -->|update password| SQL[Cloud SQL]

    BUCKET[Cloud Storage\nbrewbase-backups] -->|CMEK| KMS[Cloud KMS\nbrewbase-backup-key\nus-central1 key ring]
    BQ[BigQuery dataset\nsensitive] -->|CMEK| KMS

    SCC[Security Command Center] -->|findings| DASHBOARD[Security dashboard\nHIGH findings]

    style SM fill:#4285f4,color:#fff
    style KMS fill:#ea4335,color:#fff
    style SCC fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The public bucket SCC finding:** A developer created a Cloud Storage bucket with public access to serve static files. SCC's Security Health Analytics raised a HIGH finding: "Storage bucket is publicly readable." The finding linked directly to the IAM policy that needed to change. Without SCC, this misconfiguration might have persisted for months.

**The secret leak and rotation:** An API key for a third-party payment gateway was stored in a Cloud Run environment variable (not in Secret Manager). The key appeared in Cloud Build logs when it was set during deployment. After migrating to Secret Manager, the team configured rotation: a Cloud Run function regenerates the key at the payment gateway API, adds a new version to Secret Manager, and disables the old version — no manual steps.

**The CMEK compliance requirement:** A financial services customer required that encryption keys be managed exclusively by their security team, not Google. They created a Cloud KMS key ring in `us-central1` with a 90-day rotation policy, applied it as CMEK to their BigQuery dataset and Cloud Storage backups. When the team offboarded from the platform, they disabled the KMS key — all encrypted data became unreadable within minutes without any manual data deletion.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)
REGION=us-central1

# --- Enable APIs ---
gcloud services enable \
  secretmanager.googleapis.com \
  cloudkms.googleapis.com \
  --project="$PROJECT"

# --- Secret Manager: create a secret ---
echo -n "initial-db-password-$(date +%s)" | \
  gcloud secrets create brewbase-db-password \
  --data-file=- \
  --replication-policy=user-managed \
  --locations="$REGION" \
  --project="$PROJECT"

# Add a new version (rotation)
echo -n "rotated-db-password-$(date +%s)" | \
  gcloud secrets versions add brewbase-db-password \
  --data-file=- \
  --project="$PROJECT"

# List versions
gcloud secrets versions list brewbase-db-password \
  --project="$PROJECT"

# Access the latest version
gcloud secrets versions access latest \
  --secret=brewbase-db-password \
  --project="$PROJECT"

# Disable old version (keep data, prevent access)
gcloud secrets versions disable 1 \
  --secret=brewbase-db-password \
  --project="$PROJECT"

# Grant access to the Cloud Run SA
gcloud secrets add-iam-policy-binding brewbase-db-password \
  --member="serviceAccount:brewbase-app@$PROJECT.iam.gserviceaccount.com" \
  --role="roles/secretmanager.secretAccessor" \
  --project="$PROJECT"

# Configure rotation notification
gcloud secrets update brewbase-db-password \
  --next-rotation-time="2027-01-01T00:00:00Z" \
  --rotation-period="2592000s" \
  --topics="projects/$PROJECT/topics/secret-rotation" \
  --project="$PROJECT" 2>/dev/null || echo "Topic not yet created"

# --- Cloud KMS: create key ring and key ---
gcloud kms keyrings create brewbase-keyring \
  --location="$REGION" \
  --project="$PROJECT"

gcloud kms keys create brewbase-backup-key \
  --keyring=brewbase-keyring \
  --location="$REGION" \
  --purpose=encryption \
  --rotation-period=7776000s \
  --next-rotation-time=$(date -u -d '+90 days' '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || \
    python3 -c "from datetime import datetime, timedelta; print((datetime.utcnow()+timedelta(days=90)).strftime('%Y-%m-%dT%H:%M:%SZ'))") \
  --project="$PROJECT"

# Grant Cloud Storage SA permission to use the key
GCS_SA="service-$(gcloud projects describe $PROJECT --format=value(projectNumber))@gs-project-accounts.iam.gserviceaccount.com"
gcloud kms keys add-iam-policy-binding brewbase-backup-key \
  --keyring=brewbase-keyring \
  --location="$REGION" \
  --member="serviceAccount:$GCS_SA" \
  --role="roles/cloudkms.cryptoKeyEncrypterDecrypter" \
  --project="$PROJECT"

# Apply CMEK to a Cloud Storage bucket
KEY_RESOURCE="projects/$PROJECT/locations/$REGION/keyRings/brewbase-keyring/cryptoKeys/brewbase-backup-key"
gcloud storage buckets create gs://brewbase-backups-$PROJECT \
  --location="$REGION" \
  --default-kms-key="$KEY_RESOURCE" \
  --uniform-bucket-level-access \
  --project="$PROJECT"

# Verify CMEK is applied
gcloud storage buckets describe gs://brewbase-backups-$PROJECT \
  --format="value(encryption.defaultKmsKeyName)" \
  --project="$PROJECT"

# Encrypt/decrypt using KMS directly (for application-level encryption)
echo -n "sensitive-data" > /tmp/plaintext.txt
gcloud kms encrypt \
  --keyring=brewbase-keyring \
  --key=brewbase-backup-key \
  --location="$REGION" \
  --plaintext-file=/tmp/plaintext.txt \
  --ciphertext-file=/tmp/ciphertext.bin \
  --project="$PROJECT"

gcloud kms decrypt \
  --keyring=brewbase-keyring \
  --key=brewbase-backup-key \
  --location="$REGION" \
  --ciphertext-file=/tmp/ciphertext.bin \
  --plaintext-file=/tmp/decrypted.txt \
  --project="$PROJECT"
cat /tmp/decrypted.txt

# --- Security Command Center (requires org-level access) ---
# List HIGH and CRITICAL findings at the project level
gcloud scc findings list \
  --organization=ORG_ID \
  --filter="state=ACTIVE severity=HIGH OR severity=CRITICAL" \
  --format="table(findingClass,category,resourceName,createTime)" 2>/dev/null || \
  echo "SCC requires organization-level access"

# --- Cleanup ---
# gcloud secrets delete brewbase-db-password --quiet
# gcloud kms keys versions destroy 1 --key=brewbase-backup-key --keyring=brewbase-keyring --location="$REGION"
# gcloud storage rm -r gs://brewbase-backups-$PROJECT
```

## 8. Hands-on lab

See [labs/LAB19_Security_posture_for_Brewbase/README.md](../labs/LAB19_Security_posture_for_Brewbase/README.md).

**Goal:** Create a Secret Manager secret for the database password with two versions; disable version 1; grant the app SA access; create a KMS key ring and key with 90-day rotation; create a Cloud Storage bucket with CMEK; verify data written to the bucket is encrypted with the customer-managed key.

**Success criteria:**
- `gcloud secrets versions access latest` returns the correct password
- `gcloud secrets versions list` shows version 1 as DISABLED and version 2 as ENABLED
- `gcloud storage buckets describe` shows `defaultKmsKeyName` pointing to the brewbase-backup-key
- Object written to the CMEK bucket is encrypted (decrypt attempt without KMS access returns error)

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Destroying a secret version still in use | App returns "version not found" | Disable the version first; only destroy after confirming no active service uses it |
| KMS key in wrong location | CMEK creation fails | Key must be in the same location as the resource it protects |
| Cloud Storage SA missing KMS Encrypter/Decrypter | Bucket creation with CMEK fails | Grant `roles/cloudkms.cryptoKeyEncrypterDecrypter` to the GCS service agent SA |
| Secret version not "latest" in Cloud Run | App uses old password after rotation | Cloud Run must redeploy to pick up the new secret version on `latest` |
| SCC findings not visible | SCC dashboard empty | SCC Standard is enabled per organisation; ensure the scan has run (may take 24h on first enable) |

## 10. Best practices

1. **Store all secrets in Secret Manager** — environment variables, config files, and code comments are insecure storage for credentials.
2. **Implement automated secret rotation** — manual rotation is error-prone and infrequently done; automate with a Cloud Run function and Pub/Sub rotation notifications.
3. **Apply CMEK to regulated data stores** — BigQuery datasets and Cloud Storage buckets containing PII or financial data should use CMEK for compliance and key lifecycle control.
4. **Triage SCC HIGH and CRITICAL findings weekly** — set up Pub/Sub notifications for new HIGH findings and assign ownership within 48 hours.
5. **Destroy secret versions that are no longer needed** — disabled versions still count toward audit trails; destroyed versions are unrecoverable and reduce the attack surface.
6. **Enable SCC Premium for Event Threat Detection** — real-time detection of active threats is significantly more valuable than weekly posture scans.

## 11. Knowledge check

1. Secret Manager versioning allows:
   a) Multiple teams to access different values for the same secret name
   b) Multiple versions of a secret to exist simultaneously, with the ability to disable or destroy old versions
   c) Secrets to be automatically rotated without application changes
   d) Secrets to be shared across projects without IAM grants

2. CMEK (Customer-Managed Encryption Keys):
   a) Prevents any Google employee from accessing data stored in Google Cloud
   b) Uses a customer-managed KMS key to encrypt data; disabling the key makes data unreadable, giving the customer control over key lifecycle
   c) Encrypts data at the application level before it reaches Google Cloud
   d) Is required for all Cloud Storage buckets by default

3. Security Command Center Security Health Analytics detects:
   a) Active network intrusion attempts in real time
   b) Configuration misconfigurations such as public buckets, overly permissive IAM, and missing audit logs
   c) Code vulnerabilities in application source
   d) DDoS attacks against load balancers

4. The recommended way to allow a Cloud Run service to access a Secret Manager secret is:
   a) Download the secret value and bake it into the container image
   b) Use `gcloud secrets versions access` in a startup script and store in an environment variable
   c) Grant `roles/secretmanager.secretAccessor` to the Cloud Run service account and use `--set-secrets` at deploy time
   d) Grant `roles/secretmanager.admin` to the Cloud Run service account

**Answers:** 1-b, 2-b, 3-b, 4-c

## 12. Practical assignment

1. Implement **automated secret rotation** for `brewbase-db-password`: create a Pub/Sub topic `secret-rotation`, configure the secret's rotation period to 30 days, deploy a Cloud Run function that generates a new password, updates Cloud SQL, and adds a new secret version on each rotation trigger.
2. Apply CMEK to the **BigQuery billing analytics dataset** using the `brewbase-backup-key`. Verify the dataset's `encryptionConfiguration` shows the key after creation.
3. Enable **SCC Standard** (free tier) on the project/organisation and query the findings for the Brewbase project. Document the top 3 findings by severity and their remediation steps.

## 13. Lesson summary

Security Command Center provides a unified view of misconfigurations and active threats across the Google Cloud environment — triage HIGH findings within 48 hours. Secret Manager stores credentials with versioning, rotation notifications, and per-secret IAM — always prefer it over environment variables and config files. Cloud KMS manages cryptographic keys with CMEK support for Cloud Storage, BigQuery, and Pub/Sub — CMEK gives key lifecycle control but does not protect against a compromised account with KMS decrypt permissions. Automate secret rotation with Pub/Sub and Cloud Run to eliminate manual rotation as an operational burden.

## 14. Further learning

- [Security Command Center](https://cloud.google.com/security-command-center/docs) — finding sources, tiers, and notification setup
- [Secret Manager overview](https://cloud.google.com/secret-manager/docs/overview) — versioning, rotation, and access patterns
- [Cloud KMS overview](https://cloud.google.com/kms/docs/key-management-service) — key rings, versions, and CMEK integration
- [Customer-Managed Encryption Keys](https://cloud.google.com/storage/docs/encryption/customer-managed-keys) — CMEK setup for Cloud Storage
- [Envelope encryption](https://cloud.google.com/kms/docs/envelope-encryption) — DEK/KEK pattern and best practices
