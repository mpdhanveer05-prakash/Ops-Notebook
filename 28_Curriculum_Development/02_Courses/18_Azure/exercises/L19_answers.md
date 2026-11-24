---
lesson: C18-L19
type: answers
---

# L19 Answers — Provisioning AKS for Brewbase

**Q1.** What is the difference between AKS Free, Standard, and Premium tiers?

Free tier has no SLA and no guaranteed API server uptime, suitable for dev/test. Standard tier provides a 99.9% uptime SLA for the Kubernetes API server (99.95% with availability zones). Premium tier adds the Long Term Support (LTS) channel for extended Kubernetes version support. Brewbase uses Standard for production clusters.

**Q2.** Why does Brewbase use Azure CNI Overlay instead of kubenet for the AKS network plugin?

Azure CNI Overlay assigns pod IPs from a separate CIDR that does not consume IP addresses from the VNet subnet. Kubenet also uses a separate pod CIDR, but requires user-defined routes on every node and does not support some Azure networking features. Azure CNI Overlay gives each pod a real routable address within the cluster while consuming only node IPs from the VNet, allowing the VNet address space to remain compact.

**Q3.** How does workload identity federation work in AKS?

An AKS service account is annotated with the client ID of an Azure managed identity. The OIDC issuer URL of the AKS cluster is registered as a federated credential on that managed identity. When a pod uses the service account, the AKS OIDC issuer issues a Kubernetes token. The Azure workload identity webhook mutates the pod to inject that token and the managed identity client ID as environment variables. The application library exchanges the Kubernetes token for an Azure access token using the federated credential trust.

**Q4.** What is the difference between Azure RBAC for Kubernetes and Kubernetes RBAC for AKS cluster access?

Kubernetes RBAC uses `Role`/`ClusterRole` and `RoleBinding`/`ClusterRoleBinding` objects stored in etcd; identities are Kubernetes service accounts or `--admin` certificates. Azure RBAC for Kubernetes maps Azure role assignments to Kubernetes permissions, using Entra ID users and groups as principals. Azure RBAC is preferred for Brewbase because it centralises access control in Azure and eliminates the need to manage separate Kubernetes RBAC manifests for every team member.
