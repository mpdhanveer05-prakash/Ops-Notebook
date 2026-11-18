# C13-L06 Understanding and managing state: reference solution and marking notes

`labs/LAB06_Look_Inside_The_State/solution.sh` performs the lab part. Authoring note: written without Terraform, OpenTofu or Docker available; not executed, and the import ID for `docker_volume` is unverified here.

## Reference points for the report

| Item | Expected |
|---|---|
| Format `version` | 4 |
| Resource addresses | `docker_container.db`, `docker_image.db`, `docker_network.net`, `docker_volume.data` |
| Secret location | `resources[].instances[0].attributes.env` of the container contains `POSTGRES_PASSWORD=lab-only-password` |
| Risk of read access | anyone who can read the state can read the password, and can also read other attributes such as IDs and paths |

## The two rename approaches

```bash
# imperative
sed -i 's/resource "docker_container" "db"/resource "docker_container" "database"/' main.tf
terraform state mv docker_container.db docker_container.database
terraform plan -detailed-exitcode        # exit 0
```

```hcl
# declarative (in code, reviewed in the pull request)
moved {
  from = docker_container.db
  to   = docker_container.database
}
```

A reviewer sees the `moved` block in the diff and the plan line `# docker_container.db has moved to docker_container.database`; with `state mv` the reviewer sees only a code rename and must trust a command that was run outside the pull request.

## Refresh-only

After `docker stop c13-lab06-db`, `terraform plan -refresh-only` reports that the container changed outside Terraform and ends with a statement that no actions will be taken: its only effect would be to update state.

## Encryption

`grep -c top-secret-lab-value terraform.tfstate` gives 1 before and 0 after; `grep -c encrypted_data terraform.tfstate` gives 1 after. Key must live in a managed secret store or key service, not in a committed file.

## Marking notes

| Criterion | Evidence |
|---|---|
| State read correctly | version, serial, lineage, addresses, working `jq` for the password |
| Container identity preserved | same `docker inspect` ID before and after both rename approaches |
| Declarative vs imperative compared | review visibility, repeatability on other environments |
| Refresh-only understood | explains state-only update, no infrastructure actions |
| Threat statement | states protection and limits, key custody |

Common errors: believing `state rm` removes the container; leaving the renamed code without moving state and applying the destroy-and-create; claiming `sensitive` keeps the password out of state; storing the passphrase in a committed file.
