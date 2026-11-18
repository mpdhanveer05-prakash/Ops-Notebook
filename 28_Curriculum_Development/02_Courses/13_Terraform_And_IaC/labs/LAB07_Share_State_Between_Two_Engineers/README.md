# C13-LAB07 Share state between two engineers

> Lesson: [C13-L07 Remote state, locking and team workflows](../../lessons/L07_Remote_State_Locking_And_Team_Workflows.md) · Tier: `local-containers` · Cost: free · About 90 minutes · Status: draft, not yet run end to end

## Objective

Run PostgreSQL in a container as a `pg` state backend, migrate a stack's local state into it, start two applies from two shells and capture the lock error, kill one apply mid-way and see what that does to the lock, then read the network's name from a second configuration with `terraform_remote_state`. Success: one state per stack, stored in the database, consistent after the interruption.

## Environment and cost

Ubuntu 24.04 with Docker Engine and Terraform 1.16.x or OpenTofu 1.12.x. Free. PostgreSQL listens on `127.0.0.1:5433` (must be free) with the throwaway password `lab-only-password`. The optional S3 or Blob Storage backend stretch needs a cloud account and is described below, not automated.

## Prerequisites

C13-L06 and sections 1 to 8 of C13-L07.

## Tools and versions

Terraform 1.16.7 or OpenTofu 1.12.12; `kreuzwerker/docker ~> 4.0`; `postgres:17-alpine`; `nginx:1.27-alpine`. Use two terminals for step 4.

## What you will build

```text
~/c13-lab07/
  network/    a Docker network + a slow terraform_data (to keep an apply busy); state in schema "network"
  consumer/   an nginx container attached to the network, found through terraform_remote_state; schema "consumer"
```

## Steps

1. `bash setup.sh` starts PostgreSQL and copies both stacks. Then `cd ~/c13-lab07/network && terraform init && terraform apply -auto-approve` (local state at first). Note `terraform.tfstate`.
2. Migrate to the backend. Create `backend.tf` containing `terraform { backend "pg" {} }`, then supply the settings on the command line (partial configuration, so the connection string is not in Git):
   ```bash
   CONN='postgres://postgres:lab-only-password@127.0.0.1:5433/terraform_state?sslmode=disable'
   terraform init -migrate-state -backend-config="conn_str=$CONN" -backend-config="schema_name=network"
   ```
   Answer `yes` to copy the state. Expected: `Successfully configured the backend "pg"!`. Look inside the database:
   ```bash
   docker exec c13-lab07-pg psql -U postgres -d terraform_state -c 'select id, name, length(data) from network.states'
   ```
3. `terraform plan` must report no changes.
4. Two engineers, one state. In terminal A run `terraform apply -var slow_seconds=15`, confirm with `yes`, and while it runs, in terminal B run `terraform apply -var slow_seconds=15 -lock-timeout=0s`. Expected in B: `Error: Error acquiring the state lock` with lock information (ID, operation, who, when). Save it as `~/c13-lab07/lock_error.txt`.
5. Interrupt an apply. In terminal A start `terraform apply -var slow_seconds=25`, then kill the process hard from B (`kill -9 <pid>`). Run `terraform plan`. With the `pg` backend the lock is a PostgreSQL advisory lock tied to the connection, so it disappears when the process dies and the next run is not blocked. Apply with the default variable value to settle the stack (the interrupted resource may be tainted).
6. Second configuration. In `consumer/` create `backend.tf` the same way with `schema_name=consumer`, run `init` and `apply`. The container attaches to the network whose name it reads from the first stack's state. `terraform plan` is clean.
7. Optional stretch (not automated): configure an S3 bucket backend with `use_lockfile = true` (or an `azurerm` backend), observe a lock object, and note the cost.

## Validation

```bash
bash check.sh
```

Checks that PostgreSQL is up, both stacks use backend type `pg`, each has a row in its schema, both plans are clean, the lock error was captured, and the consumer container sits on the network. Output is `PASS ...` / `FAIL ...`; non-zero exit on failure. `bash solution.sh` performs all the steps.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `connection refused` on 5433 | PostgreSQL not ready or port in use | `docker logs c13-lab07-pg`; `bash setup.sh` again |
| `Backend configuration changed` | Different `-backend-config` than at the last init | `init -reconfigure` (or `-migrate-state` to move data) |
| `Error: Unsupported attribute ... outputs` in consumer | The network stack has no output yet | Apply the network stack first |
| Lock error never appears | The first apply finished before the second started | Increase `slow_seconds` |
| `Error acquiring the state lock` persists | Another session really holds it | Wait; check `Operation` and `Who` in the message before any force-unlock |

## Cleanup

```bash
bash cleanup.sh
```

Destroys both stacks (their state is in PostgreSQL, so PostgreSQL must still be running), removes the containers and network and deletes `~/c13-lab07`. Verify: `docker ps -a --filter name=c13-lab07-` is empty.

## Stretch goals

- Replace the passphrase-free connection string with `PG_CONN_STR` in the environment and drop `-backend-config` for the connection.
- Read the `lineage` of the network state from the database with `jq`.
- Compare plan time for a stack with 5 and with 50 `terraform_data` resources to see why state per component matters.
