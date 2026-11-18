# C13-L10 Multiple environments - workspaces, directories and promotion: knowledge check answers

1. **b.** The main advantage of directory-per-environment is that each environment directory has its own backend block with separate credentials and a unique state key. With workspaces, all environments share the same backend configuration and the same cloud credentials, which means a misconfiguration in one environment can affect another.

2. **c.** `terraform.workspace` returns `"default"` in the default workspace. It never returns `null` or an empty string.

3. **b.** The most likely cause is that the kubeconfig context is set to the dev cluster. The Helm provider's `kubernetes` block uses the kubeconfig context to decide which cluster to target; if the context points at dev, all releases go there regardless of which directory you are in.

4. **c.** `prevent_destroy` is the lifecycle argument that blocks destruction. It raises an error at plan time if `destroy` would be needed. `ignore_changes` suppresses drift detection for listed attributes; `create_before_destroy` controls replacement order; `replace_triggered_by` triggers replacement on another resource's change.

5. **b.** `terraform init` configures each directory with its own backend (registering the correct state key) and downloads the pinned module versions referenced in that directory's configuration. Running it once globally would not register per-environment backend keys.

6. **a.** Check the `source` URL in `prod/main.tf` for the module version pinned there. The team may have applied the bump to staging without opening a promotion PR for prod. The backend key and workspace name would not explain a version mismatch.

7. **c.** Terragrunt generates backend configuration from a single root `terragrunt.hcl`, so each environment directory stays short (unique inputs only) rather than repeating the backend block. It also runs all configurations in dependency order with `run-all`. State locking and remote backends are native Terraform/OpenTofu features.

8. **c.** `.tfdeploy.hcl` defines deployment contexts (environments) in HCP Terraform Stacks. `.tfstack.hcl` defines the components. `.tfvars` and `backend.tf` are plain Terraform files, not Stacks-specific.
