# L23 Practical Assignment — Solution

**C17-L23 — EKS: Kubernetes on AWS**

---

## Task 1: Create the EKS cluster

```bash
eksctl create cluster \
  --name brewbase \
  --region ap-south-1 \
  --version 1.30 \
  --nodegroup-name brewbase-nodes \
  --node-type t3.medium \
  --nodes 2 \
  --nodes-min 2 \
  --nodes-max 6 \
  --managed \
  --vpc-private-subnets $APP_A,$APP_B \
  --vpc-public-subnets $PUB_A,$PUB_B
# Takes ~15 minutes

aws eks update-kubeconfig --region ap-south-1 --name brewbase --profile brewbase-lab
kubectl get nodes
# Expected: 2 nodes, STATUS=Ready
```

---

## Task 2: Configure IRSA

```bash
# Enable OIDC for the cluster
eksctl utils associate-iam-oidc-provider \
  --cluster brewbase --approve

# Create the IAM service account with SQS read access
eksctl create iamserviceaccount \
  --cluster brewbase \
  --namespace default \
  --name orders-api-sa \
  --attach-policy-arn arn:aws:iam::aws:policy/AmazonSQSReadOnlyAccess \
  --approve

# Verify the service account has the correct annotation
kubectl describe serviceaccount orders-api-sa
# Expected: Annotations: eks.amazonaws.com/role-arn: arn:aws:iam::...
```

---

## Task 3: Deploy the orders-api

```bash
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
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxUnavailable: 0
      maxSurge: 1
  template:
    metadata:
      labels:
        app: orders-api
    spec:
      serviceAccountName: orders-api-sa
      containers:
      - name: orders-api
        image: 123456789012.dkr.ecr.ap-south-1.amazonaws.com/brewbase/orders-api:v1
        ports:
        - containerPort: 3000
        resources:
          requests:
            cpu: "250m"
            memory: "256Mi"
          limits:
            cpu: "500m"
            memory: "512Mi"
        readinessProbe:
          httpGet:
            path: /health
            port: 3000
          initialDelaySeconds: 5
          periodSeconds: 10
          failureThreshold: 3
        livenessProbe:
          httpGet:
            path: /health
            port: 3000
          initialDelaySeconds: 15
          periodSeconds: 20
EOF

kubectl rollout status deployment/orders-api
# Expected: deployment "orders-api" successfully rolled out
```

---

## Task 4: Install AWS LBC via Helm and deploy Ingress

```bash
# Install the AWS Load Balancer Controller
helm repo add eks https://aws.github.io/eks-charts
helm repo update

# Create IRSA for the LBC (requires the LBC IAM policy from AWS docs)
eksctl create iamserviceaccount \
  --cluster brewbase \
  --namespace kube-system \
  --name aws-load-balancer-controller \
  --attach-policy-arn arn:aws:iam::$ACCOUNT_ID:policy/AWSLoadBalancerControllerIAMPolicy \
  --approve

helm install aws-load-balancer-controller eks/aws-load-balancer-controller \
  --namespace kube-system \
  --set clusterName=brewbase \
  --set serviceAccount.create=false \
  --set serviceAccount.name=aws-load-balancer-controller

# Tag subnets for ALB discovery
aws ec2 create-tags \
  --resources $PUB_A $PUB_B \
  --tags Key=kubernetes.io/role/elb,Value=1 \
  --profile brewbase-lab

# Deploy the Service and Ingress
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
    targetPort: 3000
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

---

## Task 5: Verify ALB and traffic

```bash
# Wait for the ALB to be provisioned (~2 minutes)
kubectl get ingress orders-api
# Expected: ADDRESS shows the ALB DNS name

ALB_DNS=$(kubectl get ingress orders-api -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
curl http://$ALB_DNS/health
# Expected: {"status":"ok"} or similar

# Verify pods are receiving traffic (check ALB access logs or CloudWatch Container Insights)
kubectl logs -l app=orders-api --tail=20
```

---

## Cleanup

```bash
kubectl delete ingress orders-api
kubectl delete service orders-api
kubectl delete deployment orders-api

# Wait for ALB to be deleted (~2 minutes)
sleep 120

eksctl delete cluster --name brewbase --region ap-south-1
# Takes ~10 minutes
```
