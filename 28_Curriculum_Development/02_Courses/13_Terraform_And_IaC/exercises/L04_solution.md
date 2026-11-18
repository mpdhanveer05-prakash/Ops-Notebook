# C13-L04 Variables, outputs, locals and expressions: reference solution and marking notes

The lab reference files are in `labs/LAB04_Parameterise_The_Brewbase_Stack/files/solution/`. Authoring note: written without Terraform, OpenTofu or Docker available; not executed.

## Reference additions

`prod.tfvars`:

```hcl
environment = "prod"

services = {
  db = {
    image = "postgres:17-alpine"
  }
  cache = {
    image = "valkey/valkey:8-alpine"
    env   = { MAXMEMORY = "64mb" }
  }
  web = {
    image    = "nginx:1.27-alpine"
    port     = 8086
    replicas = 3
  }
}
```

Extra validations in `variable "services"`:

```hcl
  validation {
    condition     = contains(keys(var.services), "db")
    error_message = "services must contain a db entry."
  }

  validation {
    condition = (
      length([for s in values(var.services) : s.port if s.port != null]) ==
      length(distinct([for s in values(var.services) : s.port if s.port != null]))
    )
    error_message = "Two services publish the same host port."
  }
```

`db_password` without `default`; the output:

```hcl
output "web_urls" {
  value = [for k, i in local.instances : "http://localhost:${i.port}" if i.port != null]
}
```

Note: the lab check script relies on the default password, so the assignment version needs `TF_VAR_db_password=lab-only-password` exported before running `check.sh`.

## Marking notes

| Criterion | Evidence |
|---|---|
| prod stack plans | 5 containers (db, cache, 3 web replicas), network, image objects, local file |
| Validation messages | captured errors for `replicas = 6`, missing `db`, duplicate port |
| Secret handling | plan hides the value; learner shows it in state with `grep`; note proposes encrypted state/backend, restricted access, no secrets in Git |
| Output JSON | `jq .` parses `web_urls` |
| Precedence understanding | learner can explain which of tfvars, env var and `-var` won in each test |

Common errors: validating across variables in a tool or version that does not support it (move the rule inside the variable that owns the data); forgetting `-state` and mixing stacks; claiming that `sensitive` encrypts state; putting the password in `prod.tfvars` and committing it.

Only the first replica of `web` publishes port 8086; replicas 2 and 3 publish none, so the duplicate-port rule cannot be triggered by `replicas`.
