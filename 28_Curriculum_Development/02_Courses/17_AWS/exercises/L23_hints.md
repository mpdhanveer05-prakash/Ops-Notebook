# L23 Knowledge Check — Hints

**C17-L23 — EKS: Kubernetes on AWS**

---

**Q1.** The control plane is what AWS hosts. You still manage everything else. What are the five control-plane components in Kubernetes? Which of those does AWS handle?

**Q2.** Node IAM role: all pods on a node share it. IRSA: each pod's service account gets its own role. What is the security risk of the shared model? What protocol does IRSA use for identity federation?

**Q3.** The AWS LBC reads subnet tags to discover where to place load balancers. What tag distinguishes a public subnet (internet-facing) from a private subnet (internal)? Both need the cluster tag.

**Q4.** A readiness probe returns Pass or Fail. When it fails, what does Kubernetes remove the pod from? What does the AWS LBC do when a pod is not in the Service's endpoints?

**Q5.** The Cluster Autoscaler watches for `Pending` pods (can't be scheduled) and underutilised nodes. What is the trigger for scaling out? What is the trigger for scaling in? Does it respect pod disruption budgets?

**Q6.** EKS charges per cluster (control plane), not per node. What is the hourly cost? Worker nodes are charged separately at standard EC2 pricing. At what cluster size does EKS become cost-effective vs. self-managed?

**Q7.** `maxUnavailable=25%` means: during the update, the number of unavailable pods cannot exceed 25% of the desired count. `maxSurge=25%` means: extra pods above desired. For desired=4, what is the max number of pods that can be unavailable? What is the max total?

**Q8.** Default etcd stores secrets as base64 — not encrypted. KMS envelope encryption: the secret data is encrypted with a DEK, and the DEK is encrypted with the KMS CMK. What happens to old secrets if you disable the CMK?
