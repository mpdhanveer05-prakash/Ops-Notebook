# C13-L12 Kubernetes and application infrastructure with Terraform: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: diagnosing the broken single-stage configuration</summary>

Run `terraform plan` on the broken configuration. The error will say something like `The configuration for provider["registry.terraform.io/hashicorp/kubernetes"] depends on values that cannot be determined until apply`. This is the provider-from-unknown-values problem. Note which provider block uses a `resource` output directly in its `host`, `cluster_ca_certificate`, or `token` argument.
</details>

<details>
<summary>Hint 2: creating Stage 1 (cluster)</summary>

Move the `kind_cluster` resource and the `kubernetes` / `helm` provider configurations into a separate directory (`cluster/`). Add `output` blocks for `endpoint`, `cluster_ca_certificate`, and `token`. Configure a backend for `cluster/`. Apply Stage 1 first; verify the kind cluster is running with `kubectl get nodes`.
</details>

<details>
<summary>Hint 3: creating Stage 2 (platform)</summary>

In `platform/`, add a `data "terraform_remote_state" "cluster"` block pointing at Stage 1's backend. Configure the `kubernetes` and `helm` providers from `data.terraform_remote_state.cluster.outputs.*`. Now both providers have known values at plan time.
</details>

<details>
<summary>Hint 4: GitOps bootstrap</summary>

The GitOps bootstrap means installing the Argo CD chart with `helm_release` and creating one `kubernetes_manifest` (or a `kubectl_manifest` from a community provider) for the Brewbase `Application` CR. After that, Argo CD reconciles the application workloads; Terraform does not manage them directly. Keep the `Application` CR in a Git repository that Argo CD watches.
</details>

<details>
<summary>Hint 5: simulating cluster replacement</summary>

Delete the kind cluster manually (`kind delete cluster --name brewbase`) without changing the state. Run `terraform plan` in Stage 2 and observe the connection error. Then re-apply Stage 1 (which will recreate the cluster and update state outputs), then Stage 2 again. This demonstrates why the split is necessary.
</details>
