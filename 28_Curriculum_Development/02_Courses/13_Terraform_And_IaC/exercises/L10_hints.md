# C13-L10 Multiple environments - workspaces, directories and promotion: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: creating three-environment directory layout</summary>

Create `infra/environments/dev`, `infra/environments/staging` and `infra/environments/prod`. Each directory needs `main.tf`, `backend.tf` and an environment-specific `.tfvars` file. The `backend.tf` in each directory must have a unique key, for example `key = "dev/brewbase.tfstate"`.
</details>

<details>
<summary>Hint 2: prevent_destroy on the prod container</summary>

Add a `lifecycle` block to the container resource in `prod/main.tf`:
```hcl
lifecycle {
  prevent_destroy = true
}
```
This creates a plan-time error if anything tries to destroy the container. Test it by running `terraform destroy -target=docker_container.web` from the prod directory; it should fail with a clear message.
</details>

<details>
<summary>Hint 3: promoting a module version</summary>

Promotion is a code change: open a branch, update the `?ref=` in `staging/main.tf`, run `terraform init -upgrade && terraform plan`, save the plan output, and open a pull request. After review and merge, do the same for `prod/main.tf`. Never jump directly from dev to prod without a staging plan review.
</details>

<details>
<summary>Hint 4: documenting a deliberately introduced mistake</summary>

A good mistake to demonstrate is sharing the same backend key across two environments. Apply dev successfully, then copy the backend key to staging without changing it. Run `terraform apply` in staging and observe that it reads and overwrites dev state. Document: how you detected it (state list showed dev resources in staging), what you fixed (unique key prefix), and how to prevent it (naming convention enforced by policy or code review checklist).
</details>
