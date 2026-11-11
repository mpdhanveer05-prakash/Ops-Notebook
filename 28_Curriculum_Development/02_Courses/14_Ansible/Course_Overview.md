# C14 Configuration Management with Ansible: Course Overview

> Draft · 2026-11-11 · Companion to `syllabus.yaml`

## The problem space

Every organisation with more than a few servers eventually discovers that "the same" servers are not the same. One
web server has an older TLS configuration, another has a hot-fix nobody wrote down, and the database host was tuned
by someone who has left. Rebuilding or adding a server means reading wiki pages that are out of date and running
commands from memory. Shell scripts help, until they are run twice, run on the other Linux family, or fail halfway.

Configuration management describes the desired state of each server (packages, files, services, users, settings)
and converges hosts towards it, reporting what changed. Ansible does this without installing agents: a control node
connects over SSH (or WinRM/SSH for Windows), runs small modules, and returns structured results. Its YAML playbooks
are readable by administrators who are not programmers, which is a large part of why it is so widely adopted in
enterprise and IT-services environments.

Containers and immutable images reduce how much continuous configuration a cloud-native system needs, but they do
not remove it: VMs, databases, Windows estates, network devices, bastion hosts, golden-image builds and Kubernetes
nodes are still configured by tools like Ansible. This course teaches Ansible as a disciplined engineering practice:
idempotent, tested, versioned and reproducible.

## Where it sits in the curriculum

| Before | This course | After |
|---|---|---|
| C02 Linux: SSH, users, packages, systemd, permissions | Configuration management with Ansible for Linux and Windows | C24 Infrastructure Engineering: automation for hybrid estates (C24-L21) |
| C06 Bash and the YAML/JSON primer (C06-L14) | | P09 Ansible automation (owned) |
| C05 Python, C04 Networking, C09 Git (recommended) | Alongside: C13 (provisioning, Packer), C03/C07 (Windows remoting) | C11 pipelines run lint and Molecule |

C14 is **core** on the Infrastructure path, **recommended** on DevOps, and optional on the other paths.

## What the job market says

From our analysis of 381 postings (276 international, 105 India):

- **Ansible** appears in **22.9%** of Indian postings and is flagged as common in IT-services and infrastructure
  roles. Indian "DevOps Engineer" postings in services companies lean on Jenkins, Azure and Ansible.
- It is not a core skill in international product-company postings, which is why C14 is core only for the
  Infrastructure path and recommended for DevOps.
- **Troubleshooting** appears in **43.8%** and **61.0%** of postings: four broken-environment labs cover failed runs,
  missing hosts and slow runs, non-idempotent roles and provisioning handoffs.
- The research flagged Ansible coverage in existing free material as thin, particularly roles, inventories, Vault,
  idempotence testing with Molecule and the AWX status change. Modules 3 and 4 exist to close that gap.

Depth therefore goes into playbook craft and troubleshooting (module 2 is the largest), reusable roles and secrets
(module 3), and testing and reproducibility (module 4), rather than into many niche modules.

## What learners build

- A local estate of three VMs (Ubuntu 24.04 and Rocky Linux 9) reached by SSH keys from a control node
- Brewbase web servers (NGINX with TLS reverse proxy), API hosts running orders-api and inventory-api as systemd
  services, and a PostgreSQL host, all configured from one repository
- A zero-downtime rolling update of orders-api behind HAProxy with health checks and automatic per-host rollback
- A `brewbase.platform` collection of roles with argument specs, Vault-protected credentials with per-environment vault
  IDs, and a password rotation across hosts
- A dynamic inventory of twelve container hosts, tuned to run in less than half the original time
- Molecule scenarios on two platforms, lint and Molecule in CI, and a pinned execution environment
- IIS hosting the Brewbase inventory API on a Windows Server evaluation VM
- A provision-then-configure workflow with OpenTofu and Ansible
- Project **P09 Ansible automation** (owned by this course)

## How the course is taught

- **Problem first.** Each lesson starts from an operational pain (drifting servers, a release that took the site
  down, a password in Git) before the Ansible feature that addresses it.
- **Script first, then the tool.** Lab 1 configures hosts with a Bash loop and runs it twice, so learners see why
  idempotence matters before writing their first playbook.
- **Idempotence as the acceptance test.** Every lab checks that a second run reports `changed=0`.
- **Theory/practice balance.** About 25% explanation, 75% hands-on; 14 of 16 lessons are hands-on and 15 have labs.
- **Lab tiers.** `local-vm` for the estate and Windows; `local-containers` for Molecule, execution environments and
  scale-out. No cloud account is needed; cloud inventory plugins are shown with configuration examples.
- **Broken-environment labs.** One per module from module 2, each starting from a failed run log or symptom and
  ending with an incident note.
- **Brewbase.** Its web tier, APIs and database are the configured systems; Windows hosts the .NET inventory API.
- **Assessment.** Knowledge checks with "which variable wins" and "predict the output" items; three skill
  validations (junior troubleshooting, two intermediate builds); project P09.

## Deliberately out of scope (and who owns it)

| Topic | Owner | What C14 does instead |
|---|---|---|
| Provisioning cloud resources, Packer templates | C13 | Handoff from Terraform/OpenTofu and Ansible as a Packer provisioner (L15) |
| Linux administration itself | C02 | Assumes it; refreshes SSH and sudo where Ansible depends on them |
| Windows Server administration, PowerShell remoting and DSC | C03, C07 | Uses WinRM/SSH and DSC resources from Ansible (L14) |
| Secrets management platforms (Vault/OpenBao operation) | C21 | Consumes a secret through a lookup plugin (L10) |
| CI/CD pipeline design | C11 | Runs lint and Molecule in a workflow (L12) |
| Fleet hardening to CIS benchmarks, patching at scale, enterprise automation | C24 | Uses hardening content critically (L09); C24-L19 to L21 build on C14 |
| Network device automation | none | Not covered; mentioned as an Ansible use case |
| Puppet, Chef and Salt in depth | none | One comparison lesson (L16) |

## Currency notes (what changed)

- **AWX releases paused** (DEP-76): no AWX release since 24.6.1 (2024-07-02). The course teaches ansible-core,
  ansible-navigator and execution environments, and describes Ansible Automation Platform and other controllers.
- **ansible-core templating changes** (2.19 and later): stricter rules (conditionals must evaluate to booleans,
  untrusted strings are not templated) break many older playbooks; L06 and L08 teach the current behaviour.
- **Fully qualified collection names**: modules are referenced as `ansible.builtin.copy`, `ansible.windows.win_feature`;
  older short names and the `include` keyword appear in outdated tutorials.
- **Puppet licensing and OpenVox** (DEP-31): new Puppet builds are under Perforce terms; OpenVox is the community fork.
- **Salt package repositories moved** (DEP-77): the old repo and bootstrap domains are gone.
- **AWS OpsWorks (managed Chef/Puppet) ended** (DEP-59).
- **Vault licence and OpenBao** (DEP-36): labs use OpenBao (or Vault) for the external-secrets example.
- **CentOS 7/Stream 8 and Ubuntu 20.04 end of life** (DEP-20, DEP-40a): labs use Rocky Linux 9 and Ubuntu 24.04.
- **Windows Server 2012/R2 out of support** (DEP-40b) and **WSUS deprecated** (DEP-19): labs use Server 2025 or 2022.

Each lab will pin and record its ansible-core, collection and OS versions when written. This syllabus is a draft and
has not been tested.
