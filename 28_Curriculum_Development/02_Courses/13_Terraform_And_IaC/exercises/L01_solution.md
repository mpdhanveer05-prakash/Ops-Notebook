# C13-L01 Why infrastructure as code: reference solution and marking notes

The lab's `solution.sh` produces the behaviour table automatically. Authoring note: written on a machine without Terraform, OpenTofu or Docker; the lab and this solution were not executed.

## Expected behaviour table

| | Bash script | Declarative |
|---|---|---|
| First run | creates directories, conf, network (exit 0) | `Plan: 3 to add`, apply creates 3 |
| Second run | `mkdir` fails twice, network create fails, conf line duplicated, non-zero exit | `No changes`, plan exit code 0 |
| After deleting conf and the network by hand | re-run fails on `mkdir`, appends a new conf line, may fail on the network | `Plan: 2 to add, 0 to change, 0 to destroy`; apply repairs; next plan exit 0 |

## Model paragraphs

**Four jobs for Brewbase.** Packer builds the web VM image (or a container build produces the image) and hands its ID to Terraform/OpenTofu; Terraform/OpenTofu creates the network, VMs and DNS and hands out the addresses; Ansible configures the few settings that cannot be baked into the image; Argo CD keeps the Kubernetes workloads equal to the manifests in Git.

**Tool choice (example).** "We standardise on OpenTofu 1.12.x because it is MPL 2.0 licensed and community governed (Linux Foundation, CNCF sandbox), and our configurations avoid features unique to Terraform so we can switch back if needed. Terraform stays acceptable for teams that use HCP Terraform. Terraform after 1.5.x is under the BSL, which does not restrict managing our own infrastructure but adds a governance risk." A Terraform choice with a reasoned argument (largest community, HCP features, employer demand) is equally acceptable.

## Marking notes

| Criterion | Evidence |
|---|---|
| Idempotence demonstrated | plan exit code 0 after apply; screenshot or log of both second runs |
| Repair demonstrated | deleted file restored by apply, further plan exit 0 |
| Map correct | each of the four tools placed once in its centre of gravity |
| Licence facts correct | BSL and MPL named; 2023 date; no claim that Terraform is open source today |
| Repository hygiene | at least two commits; no `.terraform/` or `*.tfstate` tracked |

Common errors: describing OpenTofu as "just a plugin" for Terraform; saying the BSL forbids all commercial use; placing Ansible as a provisioning tool for cloud networks without noting it is possible but not its centre of gravity.
