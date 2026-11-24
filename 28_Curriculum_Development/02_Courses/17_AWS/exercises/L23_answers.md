# L23 Knowledge Check — Answers

**C17-L23 — EKS: Kubernetes on AWS**

---

**Q1. What does the EKS managed control plane include, and what do you manage?**

AWS manages: the Kubernetes API server, etcd, scheduler, and controller manager — replicated across 3 AZs at $0.10/hour. You manage: worker nodes (EC2 managed node groups or Fargate), workloads (Deployments, Services, Ingress), Kubernetes add-ons, and the version upgrade schedule.

---

**Q2. What is IRSA, and how does it differ from using the node's IAM role?**

IRSA uses OIDC identity federation to bind a Kubernetes service account to an IAM role, giving each pod its own IAM credentials. With the node's IAM role, all pods on the same EC2 instance share the same permissions — a compromised pod gains access to all permissions the node role has. IRSA follows least privilege.

---

**Q3. What subnet tags are required for the AWS Load Balancer Controller to create an internet-facing ALB?**

Public subnets must have the tag `kubernetes.io/role/elb=1`. All subnets should have `kubernetes.io/cluster/<cluster-name>=shared`. For internal ALBs, private subnets need `kubernetes.io/role/internal-elb=1`. Without `kubernetes.io/role/elb=1`, the LBC cannot create the internet-facing ALB.

---

**Q4. What is a readiness probe, and why must it be configured for pods behind an ALB?**

A readiness probe determines whether a pod is ready to receive traffic. Without it, Kubernetes marks the pod ready immediately on container start, before the application has initialised. The ALB routes traffic during this window, causing errors. Configure the readiness probe to call the `/health` endpoint.

---

**Q5. What is the Cluster Autoscaler, and when does it add or remove nodes?**

The Cluster Autoscaler adjusts node group capacity. It adds nodes when pods are in `Pending` state due to insufficient resources. It removes underutilised nodes (< 50% requested for 10 minutes) when pods can be rescheduled elsewhere. It respects pod disruption budgets.

---

**Q6. What is the EKS control plane pricing model?**

EKS charges $0.10/hour per cluster for the managed control plane (~$72/month), regardless of the number of nodes or pods. Worker node costs are separate (EC2 On-Demand for managed node groups, or Fargate pod pricing).

---

**Q7. What is a Kubernetes Deployment's rolling update strategy, and how does it ensure zero downtime?**

Rolling update launches a new pod (v2), waits for its readiness probe to pass, then terminates one old pod (v1). This repeats until all pods are updated. `maxUnavailable` (default 25%) limits pods that can be unavailable; `maxSurge` (default 25%) limits extra pods running simultaneously. Traffic always routes to Ready pods.

---

**Q8. What is KMS envelope encryption for EKS secrets?**

Kubernetes secrets are base64-encoded in etcd by default, not encrypted. KMS envelope encryption encrypts each secret with a data encryption key (DEK), and the DEK is encrypted with a customer-managed KMS key. The CMK never leaves KMS. Enable at cluster creation; existing secrets must be re-encrypted separately.
