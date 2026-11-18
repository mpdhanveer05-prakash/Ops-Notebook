# C13-L07 Remote state, locking and team workflows: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: migrating</summary>

Apply the `inventory` stack with local state first. Add `backend.tf` containing only `terraform { backend "pg" {} }`. Then `terraform init -migrate-state -backend-config="conn_str=$CONN" -backend-config="schema_name=inventory"`. Run `terraform plan`; it must say no changes. Keep `CONN` in your shell or an uncommitted file.
</details>

<details>
<summary>Hint 2: remote state then data source</summary>

For the data source version use `data "docker_network" "shared" { name = "c13-lab07-net" }` and attach the container with `data.docker_network.shared.name`. Plan again: no changes expected, because the container is attached to the same network.
</details>

<details>
<summary>Hint 3: getting a lock error</summary>

Add a `terraform_data` with `triggers_replace = [var.slow_seconds]` and a `local-exec` provisioner running `sleep ${var.slow_seconds}`. Start `apply -var slow_seconds=15` in one terminal and `apply -var slow_seconds=15 -lock-timeout=0s` in another.
</details>

<details>
<summary>Hint 4: what the runbook must decide</summary>

Who holds it and since when; is the job still running; is any other pipeline using this state; do I have the lock ID; what will I run afterwards (plan); who do I tell. Then the backend differences: pg locks vanish with the connection, object-store lock records do not.
</details>

<details>
<summary>Hint 5: the production bucket list</summary>

Encryption at rest (and in transit), versioning, public access blocked, least-privilege access with separate read and write roles, deletion protection or object lock, access logging, a tested backup or restore, and a note on who can read the secrets inside.
</details>
