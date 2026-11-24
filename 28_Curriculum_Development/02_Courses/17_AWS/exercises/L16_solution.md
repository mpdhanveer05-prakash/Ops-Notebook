# C17-L16 — Application Load Balancer: Practical Assignment Solution

## Step 1: Create the two target groups

```bash
# API target group (port 3000, health check /health)
TG_API=$(aws elbv2 create-target-group \
  --name brewbase-api-tg \
  --protocol HTTP \
  --port 3000 \
  --vpc-id $VPC_ID \
  --target-type instance \
  --health-check-protocol HTTP \
  --health-check-path /health \
  --health-check-interval-seconds 30 \
  --healthy-threshold-count 2 \
  --unhealthy-threshold-count 3 \
  --query 'TargetGroups[0].TargetGroupArn' --output text \
  --profile brewbase-lab)
echo "API TG: $TG_API"

# Frontend target group (port 80, health check /)
TG_FRONT=$(aws elbv2 create-target-group \
  --name brewbase-frontend-tg \
  --protocol HTTP \
  --port 80 \
  --vpc-id $VPC_ID \
  --target-type instance \
  --health-check-protocol HTTP \
  --health-check-path / \
  --health-check-interval-seconds 30 \
  --healthy-threshold-count 2 \
  --unhealthy-threshold-count 3 \
  --query 'TargetGroups[0].TargetGroupArn' --output text \
  --profile brewbase-lab)
echo "Frontend TG: $TG_FRONT"
```

## Step 2: Create the ALB

```bash
ALB_ARN=$(aws elbv2 create-load-balancer \
  --name brewbase-alb \
  --subnets $PUB_A $PUB_B \
  --security-groups $SG_ALB \
  --scheme internet-facing \
  --type application \
  --query 'LoadBalancers[0].LoadBalancerArn' --output text \
  --profile brewbase-lab)
echo "ALB: $ALB_ARN"

ALB_DNS=$(aws elbv2 describe-load-balancers \
  --load-balancer-arns $ALB_ARN \
  --query 'LoadBalancers[0].DNSName' --output text \
  --profile brewbase-lab)
echo "DNS: $ALB_DNS"
```

## Step 3: Create HTTP :80 → HTTPS :443 redirect listener

```bash
aws elbv2 create-listener \
  --load-balancer-arn $ALB_ARN \
  --protocol HTTP \
  --port 80 \
  --default-actions '[{
    "Type": "redirect",
    "RedirectConfig": {
      "Protocol": "HTTPS",
      "Port": "443",
      "StatusCode": "HTTP_301"
    }
  }]' \
  --profile brewbase-lab
echo "HTTP redirect listener created"
```

## Step 4: Register instances and verify health

```bash
# Register the lab instance in the API target group
aws elbv2 register-targets \
  --target-group-arn $TG_API \
  --targets Id=$INSTANCE_ID,Port=3000 \
  --profile brewbase-lab

# Register the same instance in the frontend target group at port 80
aws elbv2 register-targets \
  --target-group-arn $TG_FRONT \
  --targets Id=$INSTANCE_ID,Port=80 \
  --profile brewbase-lab

echo "Waiting for health checks (up to 60s)..."
sleep 65

aws elbv2 describe-target-health \
  --target-group-arn $TG_API \
  --query 'TargetHealthDescriptions[*].{Target:Target.Id,State:TargetHealth.State,Reason:TargetHealth.Reason}' \
  --profile brewbase-lab
# If State=unhealthy: check that the app listens on port 3000 and /health returns 200
# and that SG_APP allows inbound from SG_ALB
```

## Step 5: Set deregistration delay to 30s on the API target group

```bash
aws elbv2 modify-target-group-attributes \
  --target-group-arn $TG_API \
  --attributes Key=deregistration_delay.timeout_seconds,Value=30 \
  --profile brewbase-lab

echo "Deregistration delay set to 30s for brewbase-api-tg"
# Why: the orders-api is stateless; each HTTP request completes in < 1 second.
# The default 300s drain time adds 4+ minutes to every deployment unnecessarily.
# 30 seconds is enough for any in-flight request to complete.
```

## Cleanup

```bash
# Deregister targets
aws elbv2 deregister-targets \
  --target-group-arn $TG_API --targets Id=$INSTANCE_ID --profile brewbase-lab
aws elbv2 deregister-targets \
  --target-group-arn $TG_FRONT --targets Id=$INSTANCE_ID --profile brewbase-lab

# Delete listeners (ALB must have no listeners before deletion)
for LISTENER in $(aws elbv2 describe-listeners --load-balancer-arn $ALB_ARN \
  --query 'Listeners[*].ListenerArn' --output text --profile brewbase-lab); do
  aws elbv2 delete-listener --listener-arn $LISTENER --profile brewbase-lab
done

# Delete ALB
aws elbv2 delete-load-balancer --load-balancer-arn $ALB_ARN --profile brewbase-lab

# Delete target groups
aws elbv2 delete-target-group --target-group-arn $TG_API --profile brewbase-lab
aws elbv2 delete-target-group --target-group-arn $TG_FRONT --profile brewbase-lab

echo "ALB cleanup complete"
```
