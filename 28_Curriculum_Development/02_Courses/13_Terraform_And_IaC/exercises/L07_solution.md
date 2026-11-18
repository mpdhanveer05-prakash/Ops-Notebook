# C13-L07 Remote state, locking and team workflows: reference solution and marking notes

The lab part is performed by `labs/LAB07_Share_State_Between_Two_Engineers/solution.sh`. Authoring note: written without Terraform, OpenTofu or Docker available; not executed. The pg backend's table layout is unverified here.

## Reference outline

```bash
CONN='postgres://postgres:lab-only-password@127.0.0.1:5433/terraform_state?sslmode=disable'
cd inventory && terraform apply -auto-approve                     # local state
printf 'terraform {\n  backend "pg" {}\n}\n' > backend.tf
terraform init -migrate-state -force-copy -backend-config="conn_str=$CONN" -backend-config="schema_name=inventory"
terraform plan -detailed-exitcode                                 # exit 0
```

Remote state coupling versus data source (model paragraphs):

- `terraform_remote_state`: reads the `network` stack's outputs through the database; requires the connection string and read access to the entire `network` schema, including anything sensitive in that state; breaks if the output is renamed.
- `data "docker_network"`: asks Docker for the network by name; needs only access to the Docker API and a naming convention; independent of how the network stack stores its state.

## Model `LOCK_RUNBOOK.md` points

1. Read: ID, operation, who, machine, created time.
2. Is the holder alive? Check CI, ask the person, check other pipelines on the same state.
3. If alive: wait or use `-lock-timeout`. If certainly dead and the backend keeps lock records: `terraform force-unlock <ID>`.
4. Afterwards: `terraform plan`; deal with tainted or missing resources (C13-L05).
5. `pg`: the advisory lock vanishes with the connection, so a stuck lock means a live session (inspect `pg_locks` and `pg_stat_activity`); object stores keep a lock object that outlives the process.
6. Record the incident and the cause.

Production state storage: encryption at rest and in transit, versioning, blocked public access, least-privilege read/write roles, deletion protection, access logs, tested restore.

## Marking notes

| Criterion | Evidence |
|---|---|
| Migration correct | pg row in `inventory.states`; backend type `pg`; plan clean |
| No secrets in code | `grep` of the committed `.tf` files finds no password or connection string |
| Lock evidence | captured error with ID and operation |
| Runbook quality | safe-unlock checks, follow-up plan, backend differences |
| Coupling analysis | access and coupling differences stated correctly |

Common errors: using `-reconfigure` and losing the state history; unlocking before checking the holder; keeping the old local `terraform.tfstate` after migration; committing the connection string.
