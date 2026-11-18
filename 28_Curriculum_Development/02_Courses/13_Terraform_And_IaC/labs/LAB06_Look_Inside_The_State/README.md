# C13-LAB06 Look inside the state

> Lesson: [C13-L06 Understanding and managing state](../../lessons/L06_Understanding_And_Managing_State.md) · Tier: `local-containers` · Cost: free · About 60 to 75 minutes · Status: draft, not yet run end to end

## Objective

Inspect a real state file with `jq`, find the database password in it, rename a resource with `state mv`, forget and re-import a volume, preview a forced replacement with `-replace`, and (with OpenTofu) encrypt the state of a second stack and show that it is unreadable without the key. Success: `plan` reports no changes after each operation, and the encrypted state hides the secret.

## Environment and cost

Ubuntu 24.04 with Docker Engine, `jq` and Terraform 1.16.x and/or OpenTofu 1.12.x. Free. The encryption part needs OpenTofu (Terraform has no state encryption); with only Terraform installed the check prints `SKIP`. The lab builds its own small stack (a network, a volume and a PostgreSQL container with the throwaway password `lab-only-password`) rather than reusing LAB04, so that it is self-contained.

## Prerequisites

C13-L04 and sections 1 to 8 of C13-L06.

## Tools and versions

Terraform 1.16.7, OpenTofu 1.12.12, `kreuzwerker/docker ~> 4.0`, `hashicorp/local ~> 2.5`, `jq`. `TOOL=tofu` makes OpenTofu the tool for the stack part.

## What you will build

```text
~/c13-lab06/
  stack/main.tf       network + volume + PostgreSQL container (given)
  enc/main.tf         a local_sensitive_file with a secret (given)
  enc/encryption.tofu you add (OpenTofu only)
```

## Steps

1. `bash setup.sh`, then `cd ~/c13-lab06/stack`; `terraform init && terraform apply`.
2. Look inside the state.
   ```bash
   jq '{version, terraform_version, serial, lineage}' terraform.tfstate
   jq -r '.resources[] | {type, name}' terraform.tfstate
   jq -r '.resources[] | select(.type=="docker_container") | .instances[0].attributes.env' terraform.tfstate
   terraform state list
   terraform state show docker_container.db
   ```
   Expected: format `version` 4, a `serial` that grows with each change, a `lineage` UUID, one entry per resource, and the line `POSTGRES_PASSWORD=lab-only-password` in clear text.
3. Rename `docker_container.db` to `docker_container.database` **in the code only** and run `terraform plan`: it wants to destroy and create the container. Undo nothing; run `terraform state mv docker_container.db docker_container.database` and plan again: no changes.
4. Forget and re-import the volume.
   ```bash
   terraform state rm docker_volume.data
   terraform plan        # shows the volume as a create: the tool forgot it
   terraform import docker_volume.data c13-lab06-data
   terraform plan        # no changes again
   ```
5. Preview a forced replacement: `terraform plan -replace=docker_volume.data` shows `-/+` and the line `# (replace requested)`-style reason. Do not apply it.
6. Refresh-only: delete nothing by hand; run `terraform plan -refresh-only` and read why it reports no differences. Then stop the container with `docker stop c13-lab06-db` and run `plan -refresh-only` and `plan` to compare what each says.
7. OpenTofu encryption. In `~/c13-lab06/enc`:
   ```bash
   tofu init && tofu apply -auto-approve
   grep -c top-secret-lab-value terraform.tfstate       # the secret is in clear text
   cp <lab>/files/enc/encryption.tofu .
   tofu apply -auto-approve -replace=local_sensitive_file.secret
   cp <lab>/files/enc/encryption_final.tofu encryption.tofu
   tofu plan; grep -c encrypted_data terraform.tfstate
   mv encryption.tofu encryption.tofu.off; tofu plan    # fails: cannot read the state
   mv encryption.tofu.off encryption.tofu
   ```

## Validation

```bash
bash check.sh
```

Checks the new address in state, the re-imported volume, clean plans, the password found in state with `jq`, the delete-then-create plan for `-replace`, and (when `tofu` exists) the encrypted state: marker present, secret absent, readable with the key, unreadable without it. Output is `PASS ...` / `FAIL ...`; non-zero exit on failure.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Cannot import non-existent remote object` | Wrong import ID | For `docker_volume` the ID is the volume name |
| After import the plan wants to change the volume | Imported attributes differ from the code | Read the diff; adjust the code to match reality |
| `tofu plan` says it cannot decrypt | The encryption block or passphrase changed | Restore the original file; never lose the key |
| `Unsupported block type "encryption"` from Terraform | Encryption code in a `.tf` file | Keep it in a `.tofu` file |
| `jq: error` | State format or path differs | Print `jq . terraform.tfstate | head -50` and adjust |

## Cleanup

```bash
bash cleanup.sh
```

Destroys both stacks and deletes `~/c13-lab06`; verify `docker ps -a --filter name=c13-lab06-` is empty.

## Stretch goals

- Run `terraform state pull | jq '.serial'`, apply a change, and pull again to see the serial rise.
- Add `plan` encryption (`plan { method = ... }`) and apply a saved plan.
- Replace the passphrase key provider with one fed from an environment variable (`TF_ENCRYPTION`) so that no key is in a file.
