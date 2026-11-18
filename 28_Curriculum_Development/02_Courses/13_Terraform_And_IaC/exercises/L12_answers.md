# C13-L12 Kubernetes and application infrastructure with Terraform: knowledge check answers

1. **b.** The provider-configuration-from-unknown-values error appears when the `kubernetes` or `helm` provider block references an output from a resource in the same configuration that is not yet created. The provider needs an endpoint to connect to at plan time, but the endpoint is `(known after apply)`, so Terraform cannot configure the provider, and the plan fails.

2. The two-stage layout splits cluster creation and cluster configuration into separate root modules. Stage 1 creates the cluster and writes its endpoint, certificate, and token to remote state. Stage 2 reads those outputs via `data.terraform_remote_state` and configures the providers from known values. The two stages are applied independently, so the providers always have a real endpoint at plan time.

3. **c.** Terraform should stop where application lifecycle changes (feature releases, config rollouts) begin. Namespaces, RBAC, cluster add-ons, and persistent infrastructure (databases, load balancers) are IaC responsibilities. Application-level deployments (rollouts, canaries, A/B) are better owned by a GitOps agent such as Argo CD or Flux, which reconciles continuously against the desired state in Git.

4. When the cluster resource is replaced (forced by a node pool size change, for example), the cluster endpoint changes. The kubernetes and helm providers in Stage 2 still hold the old endpoint in their configuration; the next plan fails with a connection error. Fix: re-apply Stage 1 to get the new outputs into state, then run Stage 2 again so the providers pick up the new endpoint from `terraform_remote_state`.

5. `terraform_remote_state` creates a tight coupling: Stage 2 depends on Stage 1's exact output names. If Stage 1 renames or removes an output, Stage 2 breaks. An alternative is to publish outputs to a parameter store or secret manager and read them with a data source; that decouples the two configurations but adds an external dependency.

6. **b.** The `helm_release` resource manages the deployment of a chart into a cluster. It corresponds to what `helm install` / `helm upgrade` does. The `kubernetes_deployment` resource creates a Deployment object directly, bypassing Helm. For add-ons packaged as Helm charts (such as Argo CD, cert-manager), `helm_release` is the right resource.

7. `terraform_remote_state` reads state outputs from another configuration. It requires the data source's `backend` and `config` to match the other configuration's backend exactly, and the IAM role running Stage 2 must have read access to the state file. The output names must match exactly. Changes to Stage 1's outputs require both configurations to be updated in concert.

8. **d.** A namespace deleted outside Terraform causes the next plan to show the namespace as a resource to create (Terraform sees it in state but it is gone from the cluster). The plan applies cleanly; the namespace is recreated. No data is lost because namespaces hold no data themselves. Pod data lives in PersistentVolumes, which are separate resources and are not deleted by namespace removal unless `persistentVolumeReclaimPolicy: Delete` is set.
