# C13-L04 Variables, outputs, locals and expressions: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the prod file</summary>

Copy `test.tfvars` to `prod.tfvars`, set `environment = "prod"`, give `web` `port = 8086` and `replicas = 3`, and give `cache` `env = { MAXMEMORY = "64mb" }`. The `env` attribute of the object is a `map(string)`.
</details>

<details>
<summary>Hint 2: validation of the services map</summary>

Add a second `validation` block to `services`. "Has a db entry": `contains(keys(var.services), "db")`. "No duplicate ports": collect the non-null ports with `[for s in values(var.services) : s.port if s.port != null]` and compare `length(ports)` with `length(distinct(ports))`. You may need a `local`-free expression, since a validation can only refer to the variable itself in older tool versions.
</details>

<details>
<summary>Hint 3: testing failures</summary>

Create small tfvars files such as `bad_nodb.tfvars` and run `terraform plan -var-file=bad_nodb.tfvars -state=x.tfstate`. Each must exit non-zero with your message. Delete these files afterwards or keep them in a `tests/` folder.
</details>

<details>
<summary>Hint 4: the password</summary>

Remove the `default` line from `db_password`. Run `TF_VAR_db_password=... terraform plan -input=false ...`. To see where it still lives: `grep -c "$TF_VAR_db_password" dev.tfstate`. In the note mention state protection (encrypted remote backend, or OpenTofu state encryption in C13-L06), access control, and keeping the password out of the repository.
</details>

<details>
<summary>Hint 5: the URLs output</summary>

`output "web_urls" { value = [for k, i in local.instances : "http://localhost:${i.port}" if i.port != null] }`. Check with `terraform output -state=prod.tfstate -json web_urls | jq .`.
</details>
