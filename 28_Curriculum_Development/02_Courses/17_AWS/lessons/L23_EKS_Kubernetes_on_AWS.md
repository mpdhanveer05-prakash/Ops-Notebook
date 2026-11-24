---
id: C17-L23
title: "Provisioning EKS for Brewbase"
course: C17
module: C17-M5
lesson_number: 23
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Amazon EKS (Elastic Kubernetes Service) is a managed Kubernetes control plane. AWS operates the Kubernetes API server, etcd, scheduler, and controller manager across multiple AZs. You manage the worker nodes (EC2 managed node groups or Fargate) and the workloads (Deployments, Services, Ingress).

EKS is the right choice when your team already uses Kubernetes, needs advanced scheduling (pod affinity, resource quotas, custom operators), or is running workloads that need features unavailable in ECS (custom schedulers, service mesh integration, Helm charts from the Kubernetes ecosystem).

This lesson covers EKS architecture, managed node groups, IAM Roles for Service Accounts (IRSA), and deploying a Kubernetes Deployment + Service + Ingress for Brewbase.

## 2. Prerequisites

- Completed C17-L06 (VPC — EKS nodes live in private subnets)
- Completed C17-L08 (IAM — IRSA uses OIDC identity federation)
- Basic Kubernetes concepts (pod, deployment, service, namespace)
- `kubectl` and `eksctl` installed locally

## 3. Learning objectives

- Explain the EKS architecture (managed control plane + self-managed or managed node groups)
- Create an EKS cluster with a managed node group using `eksctl`
- Configure IAM Roles for Service Accounts (IRSA) for pod-level IAM access without node-level permissions
- Deploy a Kubernetes Deployment, Service, and Ingress (AWS Load Balancer Controller)

## 4. Conceptual explanation

### EKS architecture

The Kubernetes control plane (API server, etcd, scheduler, controller manager) runs in AWS-managed infrastructure, replicated across 3 AZs in the same region as your cluster. You are billed $0.10/hour for the control plane regardless of how many nodes you run.

Worker nodes run your pods. EKS supports three node types:
- **Managed node group**: EC2 instances managed by EKS. EKS handles OS patches, AMI updates (via node group updates with rolling replacement), and integration with the EC2 Auto Scaling group.
- **Self-managed nodes**: you manage the EC2 instances, the Kubernetes bootstrap process, and OS updates.
- **Fargate profiles**: each pod runs on Fargate with no EC2 nodes to manage. Best for bursty, isolated workloads.

### IAM Roles for Service Accounts (IRSA)

In traditional Kubernetes, pod access to AWS APIs uses the node's IAM role — all pods on the same node share the same IAM permissions. IRSA uses OpenID Connect (OIDC) identity federation to grant each Kubernetes service account its own IAM role, following least privilege.

**How it works**:
1. EKS exposes an OIDC issuer URL for the cluster.
2. You create an IAM role with a trust policy that allows the OIDC issuer to assume the role, restricted to a specific Kubernetes service account.
3. The pod references the service account; the EKS pod identity webhook injects an AWS token into the pod's environment.
4. The AWS SDK exchanges the token for temporary IAM credentials using `sts:AssumeRoleWithWebIdentity`.

**Brewbase IRSA example**: the orders-api pod needs to read from SQS. Its Kubernetes service account is bound to an IAM role with `sqs:ReceiveMessage` only on the specific queue ARN.

### AWS Load Balancer Controller

The AWS Load Balancer Controller is a Kubernetes controller that watches for Kubernetes `Ingress` resources and creates AWS ALBs, and watches for `Service` resources of type `LoadBalancer` and creates AWS NLBs.

For HTTP/HTTPS routing (ALB), use Kubernetes `Ingress` with `kubernetes.io/ingress.class: alb`. The controller provisions an ALB with listeners and target groups, and handles SSL termination with ACM.

The AWS Load Balancer Controller is installed via Helm and runs as a Deployment in the `kube-system` namespace. It needs an IAM role (via IRSA) with permissions to create and manage ALBs.

### Node group sizing and scaling

EKS managed node groups use the standard EC2 Auto Scaling group under the hood. The Cluster Autoscaler (a Kubernetes controller) watches for pods in `Pending` state (not enough resources to schedule) and increases the node group's desired capacity. When nodes are underutilised, the Cluster Autoscaler cordons and drains the node and decreases the desired capacity.

### Key terms

| Term | Definition |
|---|---|
| Managed node group | EC2 worker nodes managed by EKS (OS patches, AMI updates, ASG integration) |
| IRSA | IAM Roles for Service Accounts — pod-level IAM access via OIDC |
| OIDC | OpenID Connect — the identity federation protocol EKS uses for IRSA |
| AWS LBC | AWS Load Balancer Controller — creates ALBs/NLBs from Kubernetes Ingress/Service resources |
| Cluster Autoscaler | A Kubernetes controller that adjusts node group capacity based on pending pods |
| `eksctl` | A CLI tool that simplifies EKS cluster creation and node group management |

## 5. Architecture and working principles

```mermaid
%% C17-D14 — EKS cluster sequence: kubectl apply → API server → scheduler → node → pod
sequenceDiagram
    participant Dev as Developer
    participant KC as kubectl
    participant API as EKS API Server<br/>(control plane)
    participant Sched as Scheduler
    participant Node as Managed Node<br/>(EC2 Worker)
    participant Pod as Pod (orders-api)
    participant LB as ALB (AWS LBC)

    Dev->>KC: kubectl apply -f deployment.yaml
    KC->>API: POST /deployments
    API->>Sched: New pods needed
    Sched->>API: Assign pods to nodes
    API->>Node: Kubelet notified
    Node->>Pod: Pull image, start container
    Dev->>KC: kubectl apply -f ingress.yaml
    KC->>API: POST /ingresses
    API->>LB: AWS LBC creates ALB
    LB->>Pod: Route traffic
```

## 6. Real-world engineering examples

**Zero-downtime upgrade**: Brewbase updates the orders-api from v1 to v2. A new Deployment revision is applied. Kubernetes performs a rolling update: it launches 1 new pod (v2), waits for it to become `Ready` (passes the readiness probe), then terminates 1 old pod (v1). The process repeats for all pods. During the update, the ALB (via the AWS LBC) always routes traffic to healthy pods. No downtime if the readiness probe is correctly configured.

**Cost optimisation with Spot and Fargate profiles**: Brewbase runs the stateless orders-api on Spot managed node groups (up to 70% cost reduction) and uses Fargate profiles for the Python worker. The Cluster Autoscaler scales the Spot node group based on queue depth (using KEDA — Kubernetes Event-Driven Autoscaling). When Spot interruptions occur, the pods are rescheduled onto other Spot instances or On-Demand fallback.

## 7. Technical demonstration

```bash
# 1. Create the EKS cluster with eksctl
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

# 2. Configure kubectl
aws eks update-kubeconfig \
  --region ap-south-1 \
  --name brewbase \
  --profile brewbase-lab
kubectl get nodes
# Expected: 2 nodes, STATUS=Ready

# 3. Create IRSA for the orders-api service account
eksctl create iamserviceaccount \
  --cluster brewbase \
  --namespace default \
  --name orders-api-sa \
  --attach-policy-arn arn:aws:iam::aws:policy/AmazonSQSReadOnlyAccess \
  --approve

# 4. Deploy the orders-api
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
        image: 123456789012.dkr.ecr.ap-south-1.amazonaws.com/brewbase/orders-api:v1
        ports:
        - containerPort: 3000
        readinessProbe:
          httpGet:
            path: /health
            port: 3000
          initialDelaySeconds: 5
          periodSeconds: 10
EOF

# 5. Expose via Kubernetes Service and Ingress (requires AWS LBC installed)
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

kubectl get ingress orders-api
# Expected: ADDRESS shows the ALB DNS name after ~2 minutes
```

## 8. Hands-on lab

See [LAB23 — Deploy Brewbase on EKS with IRSA and the AWS Load Balancer Controller](../labs/LAB23_Deploy_Brewbase_on_EKS/README.md) for the full instructions.

## 9. Common mistakes and troubleshooting
- **Not configuring a readiness probe**: without a readiness probe, Kubernetes marks a pod as ready as soon as the container starts, before the application is ready to serve traffic. The ALB routes traffic to the pod immediately, causing errors during application startup. Always configure a readiness probe that checks the application's health endpoint.
- **Using the node's IAM role for pod-level AWS access**: if all pods on a node share the node's IAM role and one pod is compromised, the attacker has access to all AWS resources the node's role allows. Use IRSA to give each pod's service account only the permissions it needs.
- **Forgetting to tag subnets for the AWS LBC**: the AWS Load Balancer Controller uses subnet tags to discover subnets for ALB placement. Public subnets must be tagged `kubernetes.io/role/elb=1` for internet-facing ALBs; private subnets must be tagged `kubernetes.io/role/internal-elb=1` for internal ALBs. Without these tags, the LBC cannot create the ALB.
- **Choosing `t3.medium` for production**: EKS nodes run Kubernetes system pods (kube-proxy, CoreDNS, VPC CNI) that consume about 0.5 vCPU and 0.5 GB memory. On a `t3.medium` (2 vCPU, 4 GB), only about 1.5 vCPU and 3 GB are allocatable for your workloads. Use `t3.large` or `t3.xlarge` to leave more room for application pods.

## 10. Best practices

- **Use managed node groups for all standard workloads**: managed node groups handle AMI updates, drain and cordon nodes before termination, and integrate with the EC2 ASG. Self-managed nodes require you to handle all this manually.
- **Pin the Kubernetes version and update deliberately**: do not let the EKS cluster auto-upgrade. Test new Kubernetes versions in staging, check for deprecated API versions (`kubectl get apiversions` and `kubectl deprecations`), and then perform a planned upgrade.
- **Use namespace resource quotas and limit ranges**: prevent a single team's workload from consuming all cluster resources. Set `ResourceQuota` per namespace (limits total CPU/memory/pods) and `LimitRange` (sets default and maximum resource requests/limits per container).
- **Enable envelope encryption for EKS secrets**: by default, Kubernetes secrets are stored in etcd as base64-encoded data (not encrypted). Enable KMS envelope encryption on the EKS cluster to encrypt etcd secrets at rest with a customer-managed key.

## 11. Knowledge check

1. **What does the EKS managed control plane include, and what do you manage?**

<details><summary>Answer</summary>
AWS manages the EKS control plane: the Kubernetes API server, etcd (the cluster state store), the scheduler (assigns pods to nodes), and the controller manager (reconciles desired vs. actual state). These run across 3 AZs in AWS-managed infrastructure, billed at $0.10/hour regardless of cluster size. You manage the worker nodes (EC2 managed node groups or Fargate), the workloads (Deployments, Services, Ingress), Kubernetes add-ons (CoreDNS, kube-proxy, AWS LBC), and the Kubernetes version upgrade schedule.
</details>

2. **What is IRSA, and how does it differ from using the node's IAM role?**

<details><summary>Answer</summary>
IRSA (IAM Roles for Service Accounts) uses OIDC identity federation to bind a Kubernetes service account to an IAM role. Each pod that uses the service account gets temporary IAM credentials scoped to that role only. With a node's IAM role, all pods on the same EC2 instance share the same IAM role — a compromised pod gains access to all permissions the node role has. IRSA follows least privilege: the orders-api service account gets only `sqs:ReceiveMessage`, while the inventory-api service account gets only `dynamodb:PutItem`.
</details>

3. **What subnet tags are required for the AWS Load Balancer Controller to create an internet-facing ALB?**

<details><summary>Answer</summary>
Public subnets that the ALB should be placed in must have the tag `kubernetes.io/role/elb=1`. Additionally, all subnets in the VPC (public and private) should have the tag `kubernetes.io/cluster/<cluster-name>=shared` or `owned` so the LBC can discover them. For internal ALBs (not internet-facing), private subnets need `kubernetes.io/role/internal-elb=1`. Without `kubernetes.io/role/elb=1` on public subnets, the LBC cannot create the internet-facing ALB and the Ingress resource stays without an ADDRESS.
</details>

4. **What is a readiness probe, and why must it be configured for pods behind an ALB?**

<details><summary>Answer</summary>
A readiness probe is a Kubernetes health check that determines whether a pod is ready to receive traffic. If the readiness probe fails, Kubernetes removes the pod from the Service's endpoints, and the AWS LBC deregisters the pod from the ALB target group. Without a readiness probe, Kubernetes marks the pod as ready immediately on container start, before the application has initialised its database connections, loaded its cache, or finished its startup routine. The ALB routes traffic to the pod during this window, causing errors. Configure the readiness probe to call the application's `/health` endpoint.
</details>

5. **What is the Cluster Autoscaler, and when does it add or remove nodes?**

<details><summary>Answer</summary>
The Cluster Autoscaler is a Kubernetes controller that integrates with the EC2 Auto Scaling group behind EKS managed node groups. It adds nodes when pods are in `Pending` state due to insufficient CPU or memory on existing nodes (the scheduler cannot place the pod). It removes nodes when nodes are underutilised (< 50% CPU and memory requested for 10 minutes) and all pods on the node can be rescheduled elsewhere. It respects pod disruption budgets and does not remove nodes that have pods with `local storage` or `non-mirror pod annotations`.
</details>

6. **What is the EKS control plane pricing model?**

<details><summary>Answer</summary>
EKS charges $0.10/hour per cluster for the managed control plane, regardless of the number of worker nodes or pods. This is approximately $72/month. Worker node costs are separate: standard EC2 On-Demand pricing for managed node groups, or Fargate pod pricing ($0.000016/vCPU-second and $0.0000017/GB-second) for Fargate profiles. The control plane cost is the same whether you run 2 nodes or 200 nodes, making EKS more cost-effective at higher node counts.
</details>

7. **What is a Kubernetes Deployment's rolling update strategy, and how does it ensure zero downtime?**

<details><summary>Answer</summary>
A Kubernetes rolling update (the default strategy) updates pods one at a time (or in configurable batches). The `maxUnavailable` parameter (default 25%) limits how many pods can be unavailable during the update. The `maxSurge` parameter (default 25%) limits how many extra pods can run simultaneously. The Deployment controller launches a new pod (v2), waits for its readiness probe to pass (pod becomes Ready), then terminates one old pod (v1). The process repeats until all pods are updated. Because the ALB target group always routes only to Ready pods, traffic is unaffected as long as at least one pod remains Ready at all times.
</details>

8. **What is KMS envelope encryption for EKS secrets?**

<details><summary>Answer</summary>
By default, Kubernetes secrets stored in etcd are base64-encoded but not encrypted — anyone with access to the etcd backup has access to all secrets. EKS supports envelope encryption: each secret is encrypted with a data encryption key (DEK), and the DEK is encrypted with a customer-managed KMS key (CMK). The CMK never leaves KMS; only the encrypted DEK is stored with the secret. If the CMK is rotated or disabled, old secrets cannot be decrypted. Enable this at cluster creation with `--encryption-config` or via the EKS console; it cannot be enabled on an existing cluster without re-encrypting all existing secrets.
</details>

## 12. Practical assignment

1. Create an EKS cluster with `eksctl` with a managed node group (2 × `t3.medium`)
2. Configure IRSA for a service account that grants `sqs:ReceiveMessage` on a specific queue ARN
3. Deploy the Brewbase orders-api as a Kubernetes Deployment with a readiness probe
4. Install the AWS Load Balancer Controller via Helm and deploy an Ingress resource
5. Verify the ALB is created and traffic reaches the pods

## 13. Lesson summary

- EKS manages the Kubernetes control plane (API server, etcd, scheduler) across 3 AZs at $0.10/hour
- Managed node groups handle EC2 OS patches, AMI updates, and drain/cordon for safe termination
- IRSA binds Kubernetes service accounts to IAM roles via OIDC, providing pod-level least-privilege IAM access
- The AWS Load Balancer Controller creates ALBs from Kubernetes Ingress resources; subnets must be tagged for discovery
- Readiness probes are required for zero-downtime rolling updates and ALB traffic routing

## 14. Further learning

- [Amazon EKS User Guide](https://docs.aws.amazon.com/eks/latest/userguide/)
- [eksctl](https://eksctl.io/) — the official CLI for Amazon EKS
- [IAM Roles for Service Accounts](https://docs.aws.amazon.com/eks/latest/userguide/iam-roles-for-service-accounts.html)
- [AWS Load Balancer Controller](https://kubernetes-sigs.github.io/aws-load-balancer-controller/)
- [Cluster Autoscaler on AWS](https://github.com/kubernetes/autoscaler/blob/master/cluster-autoscaler/cloudprovider/aws/README.md)
