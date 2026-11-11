# C14 Configuration Management with Ansible: Prerequisites

> Draft · 2026-11-11

## Required knowledge

| You need to be able to... | Why C14 needs it | Taught in |
|---|---|---|
| Use SSH with keys, an SSH config file and known_hosts | Ansible's Linux transport (L01, L02, L08) | C02-L19, C02-L20 |
| Create users and groups and use sudo | become, service users (L03, L08) | C02-L06 |
| Read and set file permissions and ownership | file/template modules, "Permission denied" triage (L04, L08) | C02-L07, C02-L08 |
| Install packages with apt and dnf | package modules across two Linux families (L03) | C02-L09 |
| Write and manage systemd services | Running Brewbase APIs as services (L05, L07) | C02-L11 |
| Read logs with journalctl | Verifying and debugging services (L07, L08) | C02-L12 |
| Read and write YAML and JSON correctly | Every playbook and inventory | C06-L14 |
| Write Bash with variables, loops and exit codes | Script-vs-playbook comparison (L01), wrappers | C06-L02 to C06-L04, C06-L07 |
| Use regular expressions | lineinfile, regex filters (L03, L06) | C06-L09 |

## Recommended knowledge

| Helpful | Where it helps | Taught in |
|---|---|---|
| Python basics (data types, virtual environments) | Understanding modules, filters, testinfra (L06, L12) | C05-L01 to C05-L05, C05-L17 |
| NGINX reverse proxy, HAProxy and TLS certificates | Web tier, rolling updates (L04, L06, L07) | C04-L15, C04-L19, C04-L20 |
| Git branches, tags and pull requests | Versioned roles and CI (L09, L12) | C09-L09, C09-L10 |
| Docker or Podman basics | Molecule, execution environments (L12, L13) | C12-L04, C12-L07 |
| Windows Server remote administration | Windows hosts (L14) | C03-L17, C07-L14 |
| Terraform/OpenTofu basics | Handoff lab (L15) | C13-L02 to C13-L09 |

## Self-assessment (10 questions)

1. Which file on a server lists the public keys allowed to log in as a user?
2. What does `sudo -u postgres psql` do?
3. On Rocky Linux, which command installs NGINX, and which does the same on Ubuntu?
4. Which command makes a systemd service start at boot and start now?
5. What is wrong with this YAML: `ports: [80, 443` ?
6. In YAML, how do you write a list of two maps, each with `name` and `port` keys?
7. In Bash, what does `set -e` do?
8. What does the regular expression `^Listen\s+80$` match?
9. Which directory holds a user's SSH client configuration?
10. A file is owned by `root:root` with mode `0640`. Can the `nginx` user read it?

### Answer key

1. `~/.ssh/authorized_keys`.
2. Runs `psql` as the `postgres` user.
3. `sudo dnf install nginx` on Rocky; `sudo apt install nginx` on Ubuntu.
4. `sudo systemctl enable --now <service>`.
5. The flow sequence is not closed: it needs `]`.
6. For example:
   ```yaml
   - name: web
     port: 80
   - name: api
     port: 3000
   ```
7. Makes the script exit when a command fails (with some exceptions, such as commands in conditions).
8. A line consisting exactly of `Listen`, one or more whitespace characters, and `80`.
9. `~/.ssh/` (the file is `~/.ssh/config`).
10. No. `nginx` is neither the owner nor in the `root` group, and others have no permissions.

**Scoring:**
- **8-10 correct:** start C14.
- **5-7 correct:** start C14 after reviewing the C02 lessons (Q1-Q4, Q9-Q10) or C06 lessons (Q5-Q8) you missed.
- **Fewer than 5 correct:** take C02 and C06 first.

## Hardware, software and accounts

| Item | Requirement |
|---|---|
| Computer | 8 GB RAM minimum for Linux VMs (16 GB recommended with the Windows VM), 4 CPU cores, 60 GB free disk |
| Control node | Linux, macOS or WSL2 with Python 3, pipx, Git |
| Ansible tooling | ansible-core (current 2.19+ line), ansible-lint, Molecule, ansible-navigator, ansible-builder |
| Managed nodes | Two Ubuntu Server 24.04 and one Rocky Linux 9 VM (Multipass, VirtualBox or Hyper-V) |
| Containers | Podman or Docker (Molecule, execution environments, scale-out lab) |
| Windows | Windows Server 2025 or 2022 evaluation VM (module 5) |
| Other | OpenTofu or Terraform (L15); an OpenBao or Vault dev-server container (L10) |
| Accounts | None required; a free GitHub account for the CI part of L12 |
| Cost | Free |

## Skip guidance for experienced learners

| Module | Test-out check | If you pass |
|---|---|---|
| M1 Foundations | Build an inventory with nested groups and group_vars and explain the ansible.cfg search order | Skip M1 (still build the lab estate from LAB01) |
| M2 Playbooks | Fix LAB08 in under 40 minutes and complete the LAB05 precedence quiz without errors | Skip L04-L06; do L07 if you have not done serial rolling updates |
| M3 Reuse, secrets and scale | Pass C14-SV1 | Skip L09-L10; do L11 if you have not used inventory plugins |
| M4 Quality and operations | Pass C14-SV3 | Skip M4 |
| M5 Windows and toolchain | Configure a Windows host over WinRM HTTPS with idempotent runs | Skip L14; always do L15 and read L16 |

Learners coming from Puppet, Chef or Salt should read L16 first for orientation, then start at M1; the push model
and variable precedence are the usual stumbling blocks.
