# C13-LAB01 Script versus declaration

> Lesson: [C13-L01 Why infrastructure as code](../../lessons/L01_Why_Infrastructure_As_Code.md) · Tier: `local-containers` · Cost: free · About 40 minutes · Status: draft, not yet run end to end

## Objective

Create the same three things (a small directory tree with a config file, a message file and a Docker network) twice: once with a Bash script and once with a declarative configuration. Re-run both, damage both by hand, and record which one converges.

## Environment and cost

Ubuntu 24.04 (VM, WSL2 or native) with Docker Engine. Terraform 1.16.x **or** OpenTofu 1.12.x (either is enough here). No cloud account, no secrets, no cost. The Docker network is a local object. `terraform init` downloads two providers (`hashicorp/local`, `kreuzwerker/docker`), so you need internet access.

## Prerequisites

Sections 1 to 6 of C13-L01. You do not need to understand the HCL yet; lesson C13-L02 explains it line by line.

## Tools and versions

Record `terraform version` or `tofu version` and `docker version`. Pinned versions used by the automation: Terraform 1.16.7 and OpenTofu 1.12.12 (override with `TF_VERSION` / `TOFU_VERSION`). Set `TOOL=tofu` to prefer OpenTofu when both are installed.

## What you will build

```text
~/c13-lab01/
  script/brewbase.sh     the imperative version (given)
  script/site/...        what the script creates
  decl/main.tf           the declarative version (given)
  decl/site/...          what the configuration creates
  comparison.md          YOU WRITE (or solution.sh writes) the comparison
```

## Steps

1. Prepare the folder. `INSTALL_TOOLS=1` is for CI machines only; learners install the tool first.
   ```bash
   bash setup.sh
   cd ~/c13-lab01
   ```
2. Read `script/brewbase.sh`. Predict what the second run will do, then run it twice.
   ```bash
   ./script/brewbase.sh "$PWD/script"
   ./script/brewbase.sh "$PWD/script"
   cat script/site/conf/brewbase.conf
   ```
   Expected (messages vary slightly): the second run prints `mkdir: cannot create directory ... File exists` twice and a Docker error that the network already exists; `brewbase.conf` now contains `listen_port=8080` twice. The script is not idempotent.
3. Read `decl/main.tf`. Then apply it.
   ```bash
   cd decl
   terraform init        # or: tofu init
   terraform apply       # type yes when asked
   terraform plan -detailed-exitcode; echo "exit=$?"
   ```
   Expected: `Apply complete! Resources: 3 added, 0 changed, 0 destroyed.` and the second plan says `No changes.` with `exit=0`.
4. Damage the declarative setup by hand, as a colleague might in a hurry, and plan again.
   ```bash
   rm site/conf/brewbase.conf
   docker network rm c13-lab01-decl
   terraform plan        # shows 2 to add
   terraform apply
   terraform plan -detailed-exitcode; echo "exit=$?"
   ```
   Expected: the plan shows `Plan: 2 to add, 0 to change, 0 to destroy.`; after apply the plan returns to `No changes.`
5. Damage the script setup the same way (`rm script/site/conf/brewbase.conf`, `docker network rm c13-lab01-script`) and run the script again. Note what happens (it fails on `mkdir`, appends a new file, and fails or succeeds on the network depending on what you removed).
6. Write `comparison.md` in `~/c13-lab01` with a short table: first run, second run, content of the config after two runs, behaviour after manual damage, for both approaches. It must mention both "script" and "declarative".

## Validation

```bash
bash check.sh
```

It checks that the script duplicated the config line, that the declarative plan has exit code 0, that the state tracks three resources and that the real network and files exist, and that `comparison.md` exists. Output is `PASS ...` or `FAIL ...` lines and a non-zero exit code on any failure. To run the whole sequence unattended, use `bash setup.sh && bash solution.sh && bash check.sh && bash cleanup.sh`.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Cannot connect to the Docker daemon` | Docker not running, or your user is not in the `docker` group | Start Docker; log in again after `sudo usermod -aG docker $USER` |
| `Failed to query available provider packages` | No internet or a proxy blocks the registry | Check connectivity; the registries are registry.terraform.io (Terraform) and registry.opentofu.org (OpenTofu) |
| `network c13-lab01-decl ... already exists` on apply | A previous attempt left the network but not the state | `docker network rm c13-lab01-decl`, then apply again |
| `plan` exit code 1 | A real error (read the message); `-detailed-exitcode` uses 1 for errors, 2 for changes | Fix the error, run plan again |

## Cleanup

```bash
bash cleanup.sh
```

Destroys the declared resources, removes both networks and deletes `~/c13-lab01`. Verify with `docker network ls | grep c13-lab01` (no output).

## Stretch goals

- Make `brewbase.sh` idempotent. Count how many extra lines of checking you needed for three resources, then estimate it for thirty.
- Edit `main.tf`: change the content of `brewbase.conf` to `listen_port=9090` and read the plan before applying. Which symbol does Terraform use for an in-place change? (Answer in lesson C13-L02.)
