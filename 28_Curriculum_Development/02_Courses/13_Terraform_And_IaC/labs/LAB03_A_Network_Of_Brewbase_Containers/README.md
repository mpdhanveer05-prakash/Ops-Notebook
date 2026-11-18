# C13-LAB03 A network of Brewbase containers

> Lesson: [C13-L03 Resources, data sources, dependencies and meta-arguments](../../lessons/L03_Resources_Data_Sources_Dependencies_And_Meta_Arguments.md) · Tier: `local-containers` · Cost: free · About 75 to 90 minutes · Status: draft, not yet run end to end

## Objective

Declare a Docker network, a volume and three Brewbase containers (PostgreSQL, Valkey and an `orders-api` stand-in) with `for_each` over a map of services. Render the dependency graph. Then take a **count-based** version of the same stack, remove one service from the *middle* of its list, and compare the plan with what `for_each` does for the same removal. Success: with `for_each` the removal changes only the removed service; with `count` later services are replaced too.

## Environment and cost

Ubuntu 24.04 with Docker Engine, `jq` and one of Terraform 1.16.x or OpenTofu 1.12.x. Free. Public images `postgres:17-alpine`, `valkey/valkey:8-alpine` and `nginx:1.27-alpine` (the real `orders-api` image is not published yet, so nginx stands in for it). Throwaway password `lab-only-password` for a localhost-only container.

## Prerequisites

C13-L02 and sections 1 to 8 of C13-L03.

## Tools and versions

Terraform 1.16.7 or OpenTofu 1.12.12 (the pinned versions), provider `kreuzwerker/docker ~> 4.0`, `jq`. Record versions. Use `TOOL=tofu bash check.sh` to select OpenTofu when both are installed.

## What you will build

```text
~/c13-lab03/
  count/main.tf      the count-based version (given)
  count/without_cache.tfvars
  foreach/main.tf    YOU WRITE THIS (a skeleton is given)
```

## Steps

1. Prepare the folders: `bash setup.sh`, then `cd ~/c13-lab03/count`.
2. Read the count version. Predict the plan if you removed `"cache"` from `var.names`. Apply it, then run `terraform plan -var-file=without_cache.tfvars` and count the `-/+` and `-` lines. Do not apply the change.
   ```bash
   terraform init && terraform apply -auto-approve
   terraform plan -var-file=without_cache.tfvars
   ```
   Expected: the container at index 1 is replaced (`-/+`, `# forces replacement` on `name` and `image`) and the container at index 2 is destroyed, along with the matching image objects. `terraform destroy` before moving on.
3. In `~/c13-lab03/foreach/main.tf` write the `for_each` version. Requirements:
   - a variable `services` of type `map(string)` (service name to image) with the three defaults;
   - a network `c13-lab03-net`, a volume `c13-lab03-dbdata`;
   - `docker_image.svc` and `docker_container.svc`, both with `for_each = var.services`; containers named `c13-lab03-<key>`, the image taken from `docker_image.svc[each.key].image_id`;
   - the `db` container gets the environment `POSTGRES_PASSWORD=lab-only-password` and the volume mounted at `/var/lib/postgresql/data`; `orders` publishes port 8083 (use `dynamic` blocks or an alternative; hint 3);
   - a `precondition` that rejects an image ending in `:latest`, and a `check` block that warns when there is no `db` key;
   - every container attached to the network through `networks_advanced`.
4. Apply it and look at the graph.
   ```bash
   terraform init && terraform apply
   docker ps --filter name=c13-lab03-
   terraform graph | head -30
   terraform graph | dot -Tsvg > graph.svg     # optional; needs graphviz
   ```
5. Remove `cache` from the map and plan: one container is destroyed and nothing else changes.
   ```bash
   terraform plan -var-file=without_cache.tfvars
   ```
   Expected: `Plan: 0 to add, 0 to change, 2 to destroy.` (the container and its image object), and `docker_container.svc["db"]` / `["orders"]` untouched.
6. Break the precondition on purpose: `terraform plan -var 'services={db="postgres:latest"}'` and read the error message.
7. Write a four-line note comparing the two plans.

## Validation

```bash
bash check.sh
```

It initialises and applies the `for_each` stack, checks three running containers, renders the graph, plans the removal for both versions with `terraform show -json` and counts container deletions (1 for `for_each`, at least 2 for `count`), checks the plan after apply is clean, and destroys everything (set `KEEP=1` to keep the stacks). Output is `PASS ...` / `FAIL ...` and a non-zero exit code on failure.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Invalid for_each argument ... cannot be determined until apply` | The map's keys depend on a resource attribute | Keys must come from variables or literals (see lesson 4.5) |
| `Cycle:` error | Two resources refer to each other | Remove one reference; read the cycle path |
| PostgreSQL container exits immediately | Missing `POSTGRES_PASSWORD` | Check the `env` line |
| `port is already allocated` (8083) | Another program uses it | Free the port or change the number in both places |
| `jq: command not found` in `check.sh` | jq not installed | `sudo apt install -y jq` |

## Cleanup

```bash
bash cleanup.sh
```

Destroys both stacks, removes the network, volume and containers and deletes `~/c13-lab03`. Verify: `docker ps -a --filter name=c13-lab03-` shows nothing.

## Stretch goals

- Add a `depends_on` so the `orders` container starts after `db`, and explain why the plan did not need it for the network.
- Add `lifecycle { replace_triggered_by = [docker_volume.db] }` to the `db` container and describe when it would fire.
- Run `terraform apply -parallelism=1` and compare with the default of 10 using `time`.
