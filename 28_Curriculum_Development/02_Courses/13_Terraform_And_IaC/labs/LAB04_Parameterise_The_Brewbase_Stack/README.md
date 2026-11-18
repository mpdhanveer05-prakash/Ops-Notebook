# C13-LAB04 Parameterise the Brewbase stack

> Lesson: [C13-L04 Variables, outputs, locals and expressions](../../lessons/L04_Variables_Outputs_Locals_And_Expressions.md) · Tier: `local-containers` · Cost: free · About 60 to 75 minutes · Status: draft, not yet run end to end

## Objective

Refactor the hard-coded stack from LAB03 so that an **object variable** describes each service (image, host port, environment, replicas), validate the inputs, generate container names and labels with `locals`, render an env file with `templatefile`, and expose a connection summary as outputs. Success: `dev.tfvars` and `test.tfvars` create two different, coexisting stacks from the same code.

## Environment and cost

Ubuntu 24.04 with Docker Engine, `jq` and Terraform 1.16.x or OpenTofu 1.12.x. Free; public images `postgres:17-alpine`, `valkey/valkey:8-alpine`, `nginx:1.27-alpine`. Host ports 8084 (dev) and 8085 (test) must be free. The password in the lab is a throwaway for localhost-only containers.

## Prerequisites

C13-L03 and sections 1 to 8 of C13-L04.

## Tools and versions

Terraform 1.16.7 or OpenTofu 1.12.12 (the pinned versions), `kreuzwerker/docker ~> 4.0`, `hashicorp/local ~> 2.5`, `jq`. Use `TOOL=tofu` to prefer OpenTofu.

## What you will build

```text
~/c13-lab04/
  main.tf  variables.tf  outputs.tf     YOU WRITE (main.tf starts hard-coded)
  templates/orders.env.tftpl            YOU WRITE
  dev.tfvars  test.tfvars               YOU WRITE
  rendered/<env>.env                    generated
  dev.tfstate  test.tfstate             separate local state per stack
```

## Steps

1. `bash setup.sh`, then `cd ~/c13-lab04` and read the given `main.tf`.
2. Split and parameterise it:
   - `variables.tf`: `environment` (string, validated to `dev`, `test` or `prod`, with a message that starts `environment must be one of`); `services` as `map(object({ image = string, port = optional(number), env = optional(map(string), {}), replicas = optional(number, 1) }))` with validations (`replicas` 1 to 5, no `:latest`); `db_password` (string, sensitive, default `lab-only-password`).
   - `main.tf`: a `local.prefix` of `c13-lab04-<environment>`, shared labels, and a `local.instances` map that expands each service into `<name>-1`, `<name>-2`, ...; images with `for_each` over the distinct image names; containers with `for_each` over `local.instances`; `dynamic` blocks for `ports` (only when a port is set, first replica only) and `labels`; a `local_file` that renders `templates/orders.env.tftpl` with `templatefile` to `rendered/<environment>.env`.
   - `outputs.tf`: `summary` (environment, container names, published ports, env file) and a **sensitive** `connection_string`.
   - the template: lines for `APP_ENV`, `DB_HOST`, `DB_PORT`, `CACHE_HOST` and, with a `%{ for }` loop, one `<NAME>_HOST_PORT` line per service that has a port.
   - `dev.tfvars` (db, cache, web on port 8084) and `test.tfvars` (same, web on 8085 with `replicas = 2`).
3. Try expressions in the console before using them.
   ```bash
   terraform init
   echo 'cidrsubnet("10.0.0.0/16", 8, 2)' | terraform console
   echo 'merge({a = 1}, {b = 2})' | terraform console
   ```
   Expected: `"10.0.2.0/24"` and an object with `a` and `b`.
4. Apply both stacks with separate state files.
   ```bash
   terraform apply -var-file=dev.tfvars  -state=dev.tfstate
   terraform apply -var-file=test.tfvars -state=test.tfstate
   docker ps --filter name=c13-lab04- --format '{{.Names}}'
   cat rendered/dev.env
   terraform output -state=dev.tfstate
   terraform output -state=dev.tfstate -raw connection_string
   ```
   Expected: 3 containers for dev and 4 for test; `connection_string = <sensitive>` in the listing, the real value only with `-raw`.
5. Prove the precedence rule: `echo 'var.environment' | TF_VAR_environment=test terraform console -var-file=dev.tfvars` prints `"dev"` because `-var-file` beats the environment variable.
6. Break a rule on purpose: `terraform plan -var-file=dev.tfvars -var environment=staging` and read the validation message.

## Validation

```bash
bash check.sh
```

It formats, validates and applies both stacks, counts containers, curls both web ports, checks the rendered env files and the `summary` output, checks that `connection_string` is hidden, tests the validation message and the precedence rule, confirms both plans are clean, and destroys both (set `KEEP=1` to keep them). Output is `PASS ...` / `FAIL ...`; non-zero exit on failure.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Invalid value for input variable` | A tfvars value has the wrong type (for example a quoted port) | Read the message: it names the variable and the type expected |
| `Error: Invalid function argument` in `templatefile` | The template refers to a variable you did not pass | Add it to the map given to `templatefile` |
| `port is already allocated` | 8084/8085 in use | Change the ports in tfvars and the check script, or stop the other program |
| Both stacks fight over state | You forgot `-state=<env>.tfstate` | Use the same flag for plan, apply, output and destroy |
| `Unsupported attribute` on `each.value.port` | The object type lacks `port` | Declare it in the `services` type with `optional(number)` |

## Cleanup

```bash
bash cleanup.sh
```

Destroys both stacks, removes the networks and containers and deletes `~/c13-lab04`. Verify: `docker ps -a --filter name=c13-lab04-` shows nothing.

## Stretch goals

- Add a `prod.tfvars` with `replicas = 3` for `web` and observe the validation of `replicas`.
- Put the password in `TF_VAR_db_password` and show it does not appear in `terraform plan` output.
- Replace `local_file.env` with a version that avoids writing the password into the env file, and explain why the current file contains no password (and why it matters, see lesson section 4.9).
