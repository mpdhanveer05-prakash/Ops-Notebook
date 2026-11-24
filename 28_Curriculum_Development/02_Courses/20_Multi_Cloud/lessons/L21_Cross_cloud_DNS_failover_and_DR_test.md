---
id: C20-L21
title: "Cross-cloud DNS failover and a DR test (optional cloud lesson)"
course: C20
module: C20-M7
lesson_number: 21
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
optional: true
---

## 1. Lesson introduction

The local k8gb lab from L20 builds the skills for DNS-based global load balancing. This optional lesson deploys the same design for real: Brewbase web running on AWS and Google Cloud, health-checked failover DNS records, a DR test with measured RTO, and a full teardown with empty-resource checks in both accounts. It is the starting point for project P22. The local lab (L20) teaches the same mechanics at no cost.

**This lab costs approximately USD 1–3 for a same-day run**, plus a domain name if you don't already control one. Set a budget alert in both accounts before starting.

## 2. Prerequisites

- C20-L20: Health-checked DNS failover
- C13-L11: Terraform remote state and workspaces
- An AWS account, a Google Cloud project with billing enabled, and a domain name you control

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Deploy Brewbase web on two cloud providers from one Terraform codebase
2. Configure health-checked failover DNS records across the providers
3. Run and document a DR test with measured RTO and a written runbook
4. Clean up completely and confirm no resources remain

## 4. Conceptual explanation

### One codebase, two providers

The Terraform module structure from L13 applies here: common variables and outputs, provider-specific implementations.

**Brewbase web deployment options (avoid AWS App Runner — deprecated for new customers):**

| Provider | Service | Notes |
|---|---|---|
| **AWS** | ECS on Fargate (recommended) | Fully managed containers; no EC2 to maintain |
| **AWS** | Lambda + Function URL | Very low cost for low traffic; cold start |
| **GCP** | Cloud Run | Equivalent to Lambda/Fargate; built-in HTTP handling |

### Health-checked failover DNS records

Using Route 53 as the DNS provider (you can use any provider):

```hcl
# Health check for AWS endpoint
resource "aws_route53_health_check" "aws_web" {
  fqdn              = aws_lb.web.dns_name
  port              = 443
  type              = "HTTPS"
  resource_path     = "/health"
  failure_threshold = 3
  request_interval  = 10
}

# Health check for GCP endpoint
resource "aws_route53_health_check" "gcp_web" {
  fqdn              = google_cloud_run_service.web.status[0].url
  port              = 443
  type              = "HTTPS"
  resource_path     = "/health"
  failure_threshold = 3
  request_interval  = 10
}

# Primary failover record (AWS)
resource "aws_route53_record" "primary" {
  zone_id = aws_route53_zone.brewbase.zone_id
  name    = "www.brewbase.example.com"
  type    = "A"

  failover_routing_policy { type = "PRIMARY" }
  set_identifier  = "aws-primary"
  health_check_id = aws_route53_health_check.aws_web.id
  alias {
    name                   = aws_lb.web.dns_name
    zone_id                = aws_lb.web.zone_id
    evaluate_target_health = true
  }
}

# Secondary failover record (GCP)
resource "aws_route53_record" "secondary" {
  zone_id = aws_route53_zone.brewbase.zone_id
  name    = "www.brewbase.example.com"
  type    = "CNAME"

  failover_routing_policy { type = "SECONDARY" }
  set_identifier  = "gcp-secondary"
  ttl             = 60
  records         = [replace(google_cloud_run_service.web.status[0].url, "https://", "")]
}
```

### TLS certificates on both sides

Both endpoints must have valid TLS certificates for the health check to work (HTTPS check):

- **AWS ALB**: Use AWS Certificate Manager (ACM) — free, auto-renews, integrates with ALB
- **GCP Cloud Run**: Automatically provisions and renews TLS for custom domains

### DR test plan and evidence

A DR test must have:
1. **Test plan** (written before the test): objectives, scope, criteria for pass/fail, rollback procedure
2. **Evidence** (collected during the test): DNS change timestamp, first request to standby timestamp, traffic metric screenshots
3. **RTO measurement**: time from primary failure to first successful request on standby
4. **Report** (written after the test): actual RTO, what worked, what didn't, follow-up actions

## 5. Architecture and working principles

```mermaid
graph TD
    subgraph "Route 53 DNS"
        HC_AWS[Health check → AWS ALB\n10s interval, 3 failures]
        HC_GCP[Health check → GCP Cloud Run\n10s interval, 3 failures]
        DNS_P[Primary A record\nwww.brewbase.example.com\n→ AWS ALB]
        DNS_S[Secondary CNAME record\nwww.brewbase.example.com\n→ Cloud Run URL]
    end

    subgraph "AWS"
        ALB[Application Load Balancer]
        FARGATE[ECS on Fargate\nBrewbase web]
        ACM[ACM certificate]
    end

    subgraph "GCP"
        CLOUDRUN[Cloud Run\nBrewbase web]
        TLS[Auto-provisioned TLS]
    end

    HC_AWS -->|probe /health| ALB
    HC_GCP -->|probe /health| CLOUDRUN
    DNS_P --> ALB
    DNS_S --> CLOUDRUN
    ALB --> FARGATE
    CLOUDRUN --> TLS
    ACM --> ALB

    style DNS_P fill:#ff9900,color:#000
    style DNS_S fill:#fbbc04,color:#000
    style FARGATE fill:#ff9900,color:#000
    style CLOUDRUN fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The certificate that blocked the health check:** A team configured HTTPS health checks for their failover DNS records. The GCP Cloud Run service had a custom domain that was still pending TLS certificate issuance. The Route 53 health check for the GCP endpoint returned HTTP 400 (pending TLS setup). Route 53 marked the GCP endpoint as unhealthy — permanently — which meant it was never promoted from secondary to primary during the DR test, even when AWS was down. The root cause: TLS must be fully provisioned before HTTPS health checks can succeed. The fix: add a readiness check in the Terraform pipeline that verifies the TLS certificate is active before marking the deployment complete.

**The health check path that returned 200 for a broken service:** A team's Cloud Run health check pointed to `/` (the root path). The root path returned 200 even when the database connection pool was exhausted. During a simulated DB failure test, the health check never triggered failover — the service appeared healthy. Post-incident: health check path changed to `/health/ready` which explicitly tests database connectivity and returns 503 when the database is unreachable.

**The forgot-to-destroy mistake:** A team completed the DR test, committed the incident report, and moved on to other work. Three days later, finance flagged an unexpected AWS + GCP bill. The team had not run `terraform destroy`. The accumulated cost was $45. Post-incident: the destroy step was added to the lab checklist as a mandatory last step, with the empty-resource check pasted into the lab notes as evidence.

## 7. Technical demonstration

```hcl
# variables.tf — common interface for both providers
variable "domain_name" {
  default = "brewbase.example.com"
}
variable "brewbase_image" {
  default = "brewbase/web:1.0"
}
variable "aws_region" {
  default = "us-east-1"
}
variable "gcp_region" {
  default = "europe-west1"
}
variable "gcp_project" {}
```

```bash
# --- Provision ---
terraform init
terraform plan -out=plan.bin
terraform apply plan.bin

# Verify both endpoints
AWS_URL=$(terraform output -raw aws_web_url)
GCP_URL=$(terraform output -raw gcp_web_url)

curl -s "$AWS_URL/health"  # → {"status":"ok"}
curl -s "$GCP_URL/health"  # → {"status":"ok"}
curl -s "https://www.brewbase.example.com"  # → routes to primary (AWS)

# Verify Route 53 health checks
aws route53 list-health-checks \
  --query 'HealthChecks[*].{Id:Id,Status:HealthCheckConfig.FullyQualifiedDomainName}'

# --- DR test ---
echo "=== DR TEST START: $(date -u) ==="
echo "Pre-test DNS resolution: $(dig www.brewbase.example.com +short)"

# Stop the primary (AWS) service
aws ecs update-service \
  --cluster brewbase \
  --service web \
  --desired-count 0 \
  --region $AWS_REGION

START_TIME=$(date +%s)

# Measure failover — keep probing until request succeeds from GCP
while true; do
  RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" https://www.brewbase.example.com)
  CURRENT_IP=$(dig www.brewbase.example.com +short)
  echo "$(date -u): HTTP=$RESPONSE IP=$CURRENT_IP"
  if [ "$RESPONSE" = "200" ] && [ "$CURRENT_IP" != "$AWS_IP" ]; then
    END_TIME=$(date +%s)
    echo "=== FAILOVER COMPLETE: $((END_TIME - START_TIME)) seconds ==="
    break
  fi
  sleep 5
done

# Restore the primary
aws ecs update-service \
  --cluster brewbase \
  --service web \
  --desired-count 2 \
  --region $AWS_REGION

echo "Primary restored at: $(date -u)"

# --- Teardown (MANDATORY) ---
terraform destroy -auto-approve

# Empty-resource checks
echo "=== AWS empty-resource check ==="
aws ecs list-clusters
aws elbv2 describe-load-balancers --query 'LoadBalancers[*].LoadBalancerName'
aws route53 list-health-checks --query 'HealthChecks[*].Id'

echo "=== GCP empty-resource check ==="
gcloud run services list --region=${GCP_REGION}
gcloud dns managed-zones list
```

## 8. Hands-on lab

See [labs/LAB21_cross_cloud_dr/README.md](../labs/LAB21_cross_cloud_dr/README.md).

**Goal:** Deploy Brewbase web to AWS (ECS Fargate) and GCP (Cloud Run) with TLS, configure health-checked failover DNS, run a DR test with measured RTO, and destroy all resources with an empty-resource verification.

**Cost control:** Set a $5 budget alert in both accounts. Run destroy within 2 hours of provisioning. Paste the empty-resource check output in your lab notes as evidence.

**Success criteria:**
- Both endpoints return 200 OK with valid TLS
- DNS failover occurs within 150 seconds of primary service stopping
- DR test report written with: pre-test state, test start time, failover time, evidence, RTO, and post-test state
- `terraform destroy` completes; empty-resource checks confirm no VMs, services, load balancers, or health checks remain

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| TLS not provisioned before health checks | Health check always fails for new endpoint | Add readiness check for TLS cert before marking deploy complete |
| Health check on static path | Failover does not trigger during service degradation | Use a path that tests database and queue connectivity |
| Forgot to destroy | Unexpected bill 3 days later | Make destroy the last checklist item; use a budget alert |
| Wrong CNAME for GCP Cloud Run | DNS resolves but health check fails | Cloud Run URL format: `<service>-<hash>-<region>.a.run.app` — do not include `https://` in CNAME |

## 10. Best practices

1. **Set a budget alert before `terraform apply`** — not after; a misconfiguration can provision expensive resources.
2. **Verify TLS before testing** — `curl -v https://endpoint` to confirm the certificate is valid and issued by a trusted CA.
3. **Run the DR test before you need it** — a DR test run for the first time during an actual incident will reveal problems; run it in a low-traffic window first.
4. **Write the DR report within 24 hours** — the timeline is accurate right after the test; after 48 hours details fade.
5. **Verify empty resources after destroy** — Terraform does not always catch failed destroys; a manual CLI check is the safety net.

## 11. Knowledge check

1. For health-checked DNS failover to work with HTTPS health checks, the TLS certificate on the standby endpoint must:
   a) Be self-signed — Route 53 accepts any certificate
   b) Be valid and issued by a trusted CA — Route 53 HTTPS health checks validate the certificate
   c) Match only the standby's hostname, not the failover DNS record name
   d) Be issued by ACM — Route 53 only accepts ACM certificates for health checks

2. A DR test with an RTO of 95 seconds means:
   a) The failover must complete in under 95 seconds for the test to pass
   b) The first successful request to the standby was received 95 seconds after the primary service stopped
   c) The Route 53 health check failed 95 consecutive times before triggering failover
   d) The standby service was restarted after 95 seconds

3. After `terraform destroy`, the next step before closing the lab is:
   a) Verify in the AWS billing console that charges have stopped
   b) Run provider CLI commands to verify no services, load balancers, health checks, or test instances remain
   c) Wait 24 hours for resources to fully terminate in both clouds
   d) Check the Terraform state file to confirm it is empty

4. For this lab, AWS App Runner should NOT be used as the deployment target because:
   a) App Runner does not support TLS certificates
   b) App Runner was moved to maintenance in 2026 and is no longer available to new accounts
   c) App Runner does not support health checks
   d) App Runner is more expensive than ECS Fargate

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a full DR test plan for Brewbase web cross-cloud failover. Include: test objectives, scope, success criteria (RTO target, evidence required), test procedure (step by step), rollback procedure, and participant roles.
2. Run the DR test and complete the DR test report: pre-test state, test start time, DNS change time, first successful request to standby, total failover time (RTO), any unexpected findings, and follow-up actions.
3. Research the difference between Route 53 health checks and an independent health check service like Pingdom or Statuspage. What is the risk of using Route 53 health checks as the sole health monitoring for a service that uses Route 53 as its DNS provider?

## 13. Lesson summary

This optional lesson deploys the DNS failover skills from L20 to real cloud infrastructure. Brewbase web runs on AWS ECS Fargate and GCP Cloud Run; Route 53 health checks monitor both endpoints and automatically promote the standby when the primary fails. TLS must be fully provisioned before HTTPS health checks can succeed. Health check paths must test real service health, not static responses. Run the DR test before the actual incident — an untested DR plan is a hypothesis. After the test, run `terraform destroy` and verify empty resources in both accounts. The DR report documents RTO with evidence.

## 14. Further learning

- [AWS Route 53 failover routing](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-policy-failover.html)
- [GCP Cloud Run custom domains](https://cloud.google.com/run/docs/mapping-custom-domains)
- [AWS ECS on Fargate getting started](https://docs.aws.amazon.com/AmazonECS/latest/userguide/getting-started-fargate.html)
- [DR testing guide (AWS Well-Architected)](https://docs.aws.amazon.com/wellarchitected/latest/reliability-pillar/test-reliability.html) — DR test design and evidence
