# C13-L07 Remote state, locking and team workflows: knowledge check answers

1. **b.** `-migrate-state` copies the existing state from the old backend to the new one (asking first unless `-force-copy`). (c) describes `-reconfigure`.

2. **b.** `-reconfigure` re-initialises with the new backend settings and ignores the previous ones; it does not migrate state.

3. The message contains the lock ID, the operation (for example apply), who holds the lock and on which machine, the tool version and when it was created. First action: find out whether that person or job is still running (ask in chat, check the CI system) and wait or retry with `-lock-timeout`; do not unlock.

4. The `pg` backend uses a PostgreSQL advisory lock tied to the database session; when the process is killed its connection closes and PostgreSQL releases the lock. An S3 lock file is an object written to the bucket; nobody deletes it when the process dies. The runbook must therefore be backend-specific: for lock-record backends it includes the verified `force-unlock` procedure; for `pg` a stuck lock means a live session (check `pg_locks` and connections).

5. Checks: read the lock information (job name, time); confirm in the CI system that the job is dead and no other run is using this state; ask the owner; check the backend if possible. Then `terraform force-unlock <ID>`. Afterwards run `terraform plan` to see what the interrupted apply left behind (created resources that are in state, missing ones, tainted ones).

6. `terraform_remote_state`: simple and exact (it reads the upstream outputs), but it needs read access to the entire upstream state, including secrets, and couples the consumer to the backend layout and output names. Data source: asks the platform (by name or tag), needs only the permissions to read that object and does not depend on the other state, but needs a naming or tagging convention and cannot read values that exist only in state. Security concern: read access to the whole upstream state.

7. **b.** `use_lockfile = true` writes a lock object next to the state. The DynamoDB lock is deprecated, the backend supports encryption (`encrypt`) and bucket versioning.

8. `terraform init -backend-config="conn_str=$CONN" -backend-config="schema_name=app"` (the backend block in code is `backend "pg" {}`). The values are saved inside the `.terraform/` directory (in its `terraform.tfstate` file), so that directory must not be committed or shared.

9. Benefits (any two): faster plans (fewer refreshes), smaller blast radius, independent locks so teams do not block each other, finer access control. Cost: values shared between the pieces need a mechanism (remote state or data sources), an apply order must be managed, and there are more states and pipelines to operate.

10. HCP Terraform is a HashiCorp service that is configured with the `cloud` block, which OpenTofu does not use, so it is not available to OpenTofu users; it gives managed state, locking, remote runs and policy with a free tier capped by managed resources. A bucket backend plus CI is tool-neutral, cheap and fully under your control, but you build and operate the bootstrap, access control, run orchestration and approvals yourself.
