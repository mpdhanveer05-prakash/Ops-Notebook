# C13-L03 Resources, data sources, dependencies and meta-arguments: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: adding a service</summary>

Add `inventory = "nginx:1.27-alpine"` to the `services` default (or your tfvars file). The plan must show only the new container and its image object (`Plan: 2 to add`). If other resources appear, you changed something else.
</details>

<details>
<summary>Hint 2: guarding the database</summary>

`prevent_destroy` needs a literal value in Terraform, so it cannot say "only when `each.key` is `db`". Split the stack: a `docker_container.db` resource (with `lifecycle { prevent_destroy = true }`) and `docker_container.svc` with `for_each` over a map that excludes `db`. Use `{ for k, v in var.services : k => v if k != "db" }` for the second map. Remember the `db` image object too.
</details>

<details>
<summary>Hint 3: moving to the split layout without recreating the database</summary>

Changing the address `docker_container.svc["db"]` to `docker_container.db` is a rename, and a rename looks like destroy plus create. For this assignment you may destroy and re-apply the lab stack. (A `moved` block would avoid it; C13-L08 teaches that.)
</details>

<details>
<summary>Hint 4: the check block</summary>

An attribute of the resource is enough, for example an assertion on `docker_container.svc["orders"].must_run`. Keep it simple; a check that is always true teaches nothing, so test it by making the condition false and applying again.
</details>

<details>
<summary>Hint 5: listing changed addresses</summary>

`terraform plan -out=p.plan`, then `terraform show -json p.plan | jq -r '.resource_changes[] | select(.change.actions != ["no-op"]) | .address'`.
</details>
