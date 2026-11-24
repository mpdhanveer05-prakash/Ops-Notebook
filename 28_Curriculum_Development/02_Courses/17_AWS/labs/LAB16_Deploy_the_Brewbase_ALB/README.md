# LAB16 — Deploy the Brewbase ALB with path routing and health checks

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** ALB: ~$0.008/LCU-hour × 1 LCU × 2 hours = $0.016; ALB fixed cost: $0.008/hour × 2 hours = $0.016. Total ≈ $0.03 for 2 hours.  
**Estimated time:** ~90 minutes  

## Objective

Deploy an ALB for Brewbase with an HTTP→HTTPS redirect listener (port 80), two target groups (API on :3000, frontend on :80), health checks, and a reduced deregistration delay for the stateless API tier.

## Prerequisites

- Brewbase VPC from LAB06 (`$VPC_ID`, `$PUB_A`, `$PUB_B`, `$SG_ALB`, `$SG_APP`)
- A running EC2 instance (`$INSTANCE_ID`) in a private subnet running a simple HTTP server on ports 80 and 3000

## Setup: start simple test servers on the lab instance

Connect via SSM and start two Python HTTP servers:
```bash
aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab
```

Inside the session:
```bash
# Frontend server on port 80
sudo python3 -m http.server 80 &

# API server on port 3000 that responds to /health with 200
mkdir -p /tmp/api/health && echo '{"status":"ok"}' > /tmp/api/health/index.html
cd /tmp/api && sudo python3 -m http.server 3000 &

exit
```

## Steps

### Part A: Create target groups

1. Create the API target group:
```bash
TG_API=$(aws elbv2 create-target-group \
  --name brewbase-api-tg \
  --protocol HTTP --port 3000 \
  --vpc-id $VPC_ID --target-type instance \
  --health-check-path /health \
  --health-check-interval-seconds 30 \
  --healthy-threshold-count 2 --unhealthy-threshold-count 3 \
  --query 'TargetGroups[0].TargetGroupArn' --output text \
  --profile brewbase-lab)
echo "API TG: $TG_API"
```

2. Create the frontend target group:
```bash
TG_FRONT=$(aws elbv2 create-target-group \
  --name brewbase-frontend-tg \
  --protocol HTTP --port 80 \
  --vpc-id $VPC_ID --target-type instance \
  --health-check-path / \
  --health-check-interval-seconds 30 \
  --healthy-threshold-count 2 --unhealthy-threshold-count 3 \
  --query 'TargetGroups[0].TargetGroupArn' --output text \
  --profile brewbase-lab)
echo "Frontend TG: $TG_FRONT"
```

### Part B: Create the ALB

3. Create the ALB in public subnets:
```bash
ALB_ARN=$(aws elbv2 create-load-balancer \
  --name brewbase-alb \
  --subnets $PUB_A $PUB_B \
  --security-groups $SG_ALB \
  --scheme internet-facing --type application \
  --query 'LoadBalancers[0].LoadBalancerArn' --output text \
  --profile brewbase-lab)

ALB_DNS=$(aws elbv2 describe-load-balancers \
  --load-balancer-arns $ALB_ARN \
  --query 'LoadBalancers[0].DNSName' --output text \
  --profile brewbase-lab)
echo "ALB DNS: $ALB_DNS"
```

4. Create the HTTP redirect listener:
```bash
aws elbv2 create-listener \
  --load-balancer-arn $ALB_ARN --protocol HTTP --port 80 \
  --default-actions '[{"Type":"redirect","RedirectConfig":{"Protocol":"HTTPS","Port":"443","StatusCode":"HTTP_301"}}]' \
  --profile brewbase-lab
echo "HTTP redirect listener created"
```

5. Create an HTTP :8080 listener (simulating HTTPS without a certificate, for lab purposes):
```bash
HTTP8080=$(aws elbv2 create-listener \
  --load-balancer-arn $ALB_ARN --protocol HTTP --port 8080 \
  --default-actions Type=forward,TargetGroupArn=$TG_FRONT \
  --query 'Listeners[0].ListenerArn' --output text \
  --profile brewbase-lab)
echo "Port 8080 listener: $HTTP8080"
```

6. Add a path-based rule for `/health` → API target group:
```bash
aws elbv2 create-rule \
  --listener-arn $HTTP8080 \
  --priority 10 \
  --conditions '[{"Field":"path-pattern","Values":["/health","/api/*"]}]' \
  --actions Type=forward,TargetGroupArn=$TG_API \
  --profile brewbase-lab
echo "Path routing rule created: /health and /api/* → API TG"
```

### Part C: Register targets and verify health

7. Register the instance:
```bash
aws elbv2 register-targets \
  --target-group-arn $TG_API --targets Id=$INSTANCE_ID,Port=3000 \
  --profile brewbase-lab

aws elbv2 register-targets \
  --target-group-arn $TG_FRONT --targets Id=$INSTANCE_ID,Port=80 \
  --profile brewbase-lab

echo "Waiting 65s for health checks..."
sleep 65

aws elbv2 describe-target-health --target-group-arn $TG_API \
  --query 'TargetHealthDescriptions[*].{Target:Target.Id,State:TargetHealth.State}' \
  --profile brewbase-lab
```

8. Test the ALB (ensure SG_ALB allows inbound :8080 from your IP):
```bash
curl http://$ALB_DNS:8080/
curl http://$ALB_DNS:8080/health
# /health should return {"status":"ok"} from the API target group
```

### Part D: Tune deregistration delay

9. Reduce deregistration delay to 30 seconds:
```bash
aws elbv2 modify-target-group-attributes \
  --target-group-arn $TG_API \
  --attributes Key=deregistration_delay.timeout_seconds,Value=30 \
  --profile brewbase-lab
echo "Deregistration delay: 30s (stateless API tier)"
```

## Validation

Success criteria:
- Two target groups exist with correct health check paths
- ALB DNS resolves and is reachable on port 8080
- Path rule routes `/health` to the API TG (health check endpoint returns 200)
- Default rule routes `/` to the Frontend TG
- API TG shows `deregistration_delay.timeout_seconds: 30`
- Target health state shows `healthy` for both TGs after 65 seconds

## Cleanup

```bash
# Delete listeners
for L in $(aws elbv2 describe-listeners --load-balancer-arn $ALB_ARN \
  --query 'Listeners[*].ListenerArn' --output text --profile brewbase-lab); do
  aws elbv2 delete-listener --listener-arn $L --profile brewbase-lab
done

aws elbv2 delete-load-balancer --load-balancer-arn $ALB_ARN --profile brewbase-lab
sleep 30
aws elbv2 delete-target-group --target-group-arn $TG_API --profile brewbase-lab
aws elbv2 delete-target-group --target-group-arn $TG_FRONT --profile brewbase-lab
echo "Cleanup complete"
```

## Stretch goals (optional)

1. Enable ALB access logs: create an S3 bucket and attach a bucket policy granting `s3:PutObject` to the ELB service account for ap-south-1 (`027434742980`). Enable access logs on the ALB and make a few requests. After 5 minutes, check the S3 bucket for log files.
2. Configure sticky sessions with a 5-minute duration on the frontend target group. Use curl to verify the same target receives consecutive requests from the same client.
3. Add a fixed-response rule: create a listener rule with priority 1 that returns `200 OK {"status":"healthy"}` for the path `/ping`. Test that this response comes from the ALB itself (no backend target is involved).
