# LAB23 — Deploy Brewbase on EKS with IRSA and the AWS Load Balancer Controller

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** EKS control plane: $0.10/hr × 2hr = $0.20. 2× `t3.medium` nodes: $0.0416/hr × 2 × 2hr = $0.17. NAT Gateway (required for private node outbound): $0.045/hr × 2hr = $0.09. Total ≈ $0.46 for 2 hours.  
**Estimated time:** ~120 minutes (includes ~15 min cluster creation and ~10 min teardown)  

## Objective

Create an EKS cluster with a managed node group, configure IRSA for the orders-api service account, deploy the orders-api as a Kubernetes Deployment with readiness probes, install the AWS Load Balancer Controller, and expose the deployment via an Ingress-created ALB.

## Prerequisites

- VPC from LAB06 with public and private subnets tagged for Kubernetes
- `eksctl` and `kubectl` installed (`brew install eksctl kubectl` on Mac, or download the binaries on Linux)
- `helm` installed (`brew install helm`)
- `brewbase-lab` AWS CLI profile
- An ECR image to deploy (from LAB21, or use `nginx:alpine` as a placeholder)

## Steps

### Part A: Create the EKS cluster

1. Create the cluster (this takes ~15 minutes):
```bash
eksctl create cluster \
  --name brewbase \
  --region ap-south-1 \
  --version 1.30 \
  --nodegroup-name brewbase-nodes \
  --node-type t3.medium \
  --nodes 2 --nodes-min 2 --nodes-max 6 \
  --managed \
  --vpc-private-subnets $APP_A,$APP_B \
  --vpc-public-subnets $PUB_A,$PUB_B
```

2. Configure kubectl:
```bash
aws eks update-kubeconfig \
  --region ap-south-1 --name brewbase --profile brewbase-lab
kubectl get nodes
# Expected: 2 nodes, STATUS=Ready
```

### Part B: Configure IRSA

3. Associate the OIDC provider:
```bash
eksctl utils associate-iam-oidc-provider --cluster brewbase --approve
```

4. Create the service account with an IAM policy:
```bash
eksctl create iamserviceaccount \
  --cluster brewbase \
  --namespace default \
  --name orders-api-sa \
  --attach-policy-arn arn:aws:iam::aws:policy/AmazonSQSReadOnlyAccess \
  --approve

kubectl describe serviceaccount orders-api-sa
# Expected: Annotations includes eks.amazonaws.com/role-arn
```

### Part C: Deploy the orders-api

5. Deploy with readiness probe:
```bash
# Replace the image with your ECR image, or use nginx:alpine for testing
kubectl apply -f - << 'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: orders-api
spec:
  replicas: 2
  selector:
    matchLabels:
      app: orders-api
  template:
    metadata:
      labels:
        app: orders-api
    spec:
      serviceAccountName: orders-api-sa
      containers:
      - name: orders-api
        image: nginx:alpine
        ports:
        - containerPort: 80
        resources:
          requests:
            cpu: "100m"
            memory: "128Mi"
          limits:
            cpu: "250m"
            memory: "256Mi"
        readinessProbe:
          httpGet:
            path: /
            port: 80
          initialDelaySeconds: 5
          periodSeconds: 10
EOF

kubectl rollout status deployment/orders-api
```

### Part D: Install AWS LBC and deploy Ingress

6. Create the LBC IAM policy (download the official policy from AWS):
```bash
curl -O https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/main/docs/install/iam_policy.json

aws iam create-policy \
  --policy-name AWSLoadBalancerControllerIAMPolicy \
  --policy-document file://iam_policy.json \
  --profile brewbase-lab
```

7. Create IRSA for the LBC:
```bash
eksctl create iamserviceaccount \
  --cluster brewbase \
  --namespace kube-system \
  --name aws-load-balancer-controller \
  --attach-policy-arn arn:aws:iam::$(aws sts get-caller-identity \
    --query Account --output text --profile brewbase-lab):policy/AWSLoadBalancerControllerIAMPolicy \
  --approve
```

8. Install the LBC via Helm:
```bash
helm repo add eks https://aws.github.io/eks-charts
helm repo update

helm install aws-load-balancer-controller eks/aws-load-balancer-controller \
  --namespace kube-system \
  --set clusterName=brewbase \
  --set serviceAccount.create=false \
  --set serviceAccount.name=aws-load-balancer-controller

kubectl -n kube-system rollout status deployment/aws-load-balancer-controller
```

9. Tag subnets and deploy Service + Ingress:
```bash
aws ec2 create-tags \
  --resources $PUB_A $PUB_B \
  --tags \
    Key=kubernetes.io/role/elb,Value=1 \
    Key=kubernetes.io/cluster/brewbase,Value=shared \
  --profile brewbase-lab

kubectl apply -f - << 'EOF'
apiVersion: v1
kind: Service
metadata:
  name: orders-api
spec:
  selector:
    app: orders-api
  ports:
  - port: 80
    targetPort: 80
---
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: orders-api
  annotations:
    kubernetes.io/ingress.class: alb
    alb.ingress.kubernetes.io/scheme: internet-facing
    alb.ingress.kubernetes.io/target-type: ip
spec:
  rules:
  - http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: orders-api
            port:
              number: 80
EOF
```

10. Verify:
```bash
kubectl get ingress orders-api
# Wait ~2 minutes for the ADDRESS to appear
ALB_DNS=$(kubectl get ingress orders-api -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
curl http://$ALB_DNS/
# Expected: nginx welcome page (or your app's response)
```

## Validation

Success criteria:
- 2 nodes `STATUS=Ready`
- Service account `orders-api-sa` has the `eks.amazonaws.com/role-arn` annotation
- Deployment shows 2/2 pods `Running`
- Ingress shows an ALB DNS name in the ADDRESS field
- `curl http://$ALB_DNS/` returns HTTP 200

## Cleanup

```bash
kubectl delete ingress orders-api
kubectl delete service orders-api
kubectl delete deployment orders-api
sleep 60  # Wait for ALB deletion

eksctl delete cluster --name brewbase --region ap-south-1
# Takes ~10 minutes
```

## Stretch goals (optional)

1. **Horizontal Pod Autoscaler**: add `kubectl autoscale deployment orders-api --cpu-percent=50 --min=2 --max=8` and use a load generator to watch the HPA scale the pods.
2. **Cluster Autoscaler**: install the Cluster Autoscaler and scale the deployment to 10 replicas. Watch the ASG add new nodes to accommodate the pods.
3. **Rolling update**: update the Deployment's image (change `nginx:alpine` to `nginx:latest`) and watch `kubectl rollout status deployment/orders-api` as pods are replaced one at a time.
