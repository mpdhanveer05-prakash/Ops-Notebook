---
id: C16-L05
course: C16
module: C16-M2
title: Cloud virtual machines and cloud-init bootstrapping
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C16-L04, C02-L19]
environment: local-vm
cost: "Free (local VM; no cloud account needed)"
tools: ["Multipass or another Ubuntu Server 24.04 VM tool (VirtualBox, Hyper-V, KVM)", "cloud-init (inside the Ubuntu 24.04 cloud image)", "Python 3.12+ with PyYAML for the offline checks", "curl, ssh-keygen"]
diagrams: [C16-D04]
labs: [C16-LAB05]
deprecations: [DEP-58, DEP-40a]
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Cloud virtual machines and cloud-init bootstrapping

## 1. Lesson introduction

On a Monday morning the Brewbase IT manager used to start a new server like this: find an old PC, install Linux from a USB stick, spend an afternoon installing NGINX and copying the website, and write nothing down. If the machine died, the next person would have to guess what he had done.

A cloud virtual machine (VM) changes the first half of that story: you ask an API for a machine, and about a minute later it is running. But the *second* half, "installing and configuring what it should run", is still yours. If you do it by hand over SSH, you have rebuilt the problem in a faster place: a **snowflake server**, unique and undocumented, that nobody dares to rebuild.

The cloud answer is **bootstrapping**: you hand the new VM a short text file describing what it should become, and it configures itself on its first boot. The most widely used tool for that is **cloud-init**, which comes pre-installed in the Ubuntu cloud images used by AWS, Azure, Google Cloud and many other providers, and in Multipass on your laptop. In this lesson you will choose VM sizes sensibly, understand what a VM's **disks, images and metadata service** are, write a cloud-init file that installs and configures Brewbase's web server, and learn what keeps billing when a VM is "stopped".

**The problem this lesson solves:** a VM you configured by hand cannot be reproduced, reviewed or safely replaced. A VM described by a cloud-init file can be thrown away and rebuilt identically in a minute, which is what "design for replacement" means.

## 2. Prerequisites

- [C16-L04](L04_Your_First_Cloud_Account_Safely.md): tags, identity, cleanup habit.
- C02-L19 (services and `systemctl`), C02-L11 (users and permissions): you will read `systemctl status nginx` and check users.
- Linux command line, SSH and an editor (C02). YAML syntax (C06 recommended): indentation matters.
- For the lab: Multipass (or an Ubuntu Server 24.04 VM with a NoCloud seed) on a machine with at least 8 GB RAM. **No cloud account is needed.**

**Self-check:**

1. What does `systemctl enable --now nginx` do? (Starts the service now and at every boot.)
2. How do you read a file's permissions, for example `-rw-r--r--`? (Owner can read and write; group and others can read.)
3. What are two ways to log in to a Linux server? (SSH with a key; a password at the console. Key login is safer.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Choose an instance family and size for a stated workload profile and explain burstable CPU credits.
2. Write a cloud-init user-data file that installs and configures a web server on first boot.
3. Explain how the instance metadata service works and why token-based (session) metadata access is safer.
4. Describe how VM state (running, stopped, terminated) affects billing for compute, disks and IP addresses.

## 4. Conceptual explanation

### 4.1 What you are renting

When you launch a cloud VM you choose and receive six things:

| Item | What it is | Brewbase example |
|---|---|---|
| **Image** | A template for the boot disk: an operating system with some software pre-installed | Ubuntu Server 24.04 LTS cloud image |
| **Instance type (size)** | How many virtual CPUs (vCPUs), how much memory, what network and disk performance | 2 vCPUs, 4 GB RAM |
| **Boot disk** | A virtual disk created from the image, holding the OS | 20 GB |
| **Network interface(s)** | A private address in your virtual network, optionally a public address | Private 10.0.1.12, public address for the web server |
| **Credentials/identity** | SSH key or other access method, and optionally an identity for the VM itself | One admin user with an SSH key |
| **User-data** | A script or config file given to the VM at first boot | The cloud-init file you write in this lesson |

All of it is specified in one API call, or one page of a console, and can be recorded as code.

### 4.2 Instance families and sizes

Providers group instance types into **families** by the balance of resources:

| Family (generic name) | Optimised for | Typical use | Brewbase candidate |
|---|---|---|---|
| General purpose | Balanced CPU and memory | Web servers, small databases, most workloads | `web`, `orders-api` |
| Compute optimised | More CPU per GB of memory | Batch processing, encoding, busy web tiers | A load-test runner |
| Memory optimised | More memory per CPU | Large caches, in-memory databases, analytics | `cache` if it grew large; `postgres` with a large working set |
| Burstable (shared-core) | Low baseline CPU with the ability to burst | Test machines, small sites, lightly used services | Development and the 3 a.m. idle worker |
| Storage optimised, GPU, etc. | Fast local disks, accelerators | Databases needing high disk speed, machine learning | Not needed for Brewbase |

Naming is provider-specific and changes with each hardware generation: for example, AWS uses letters and numbers in instance names, Azure uses series letters in VM sizes, and Google Cloud uses machine-series names. **Always take the current names from the provider's documentation or pricing page.** What stays constant are the questions to ask: how many vCPUs, how much memory, how much network and disk throughput, and is the CPU dedicated or burstable?

**Sizing from a workload profile.** Write down what the workload does before you choose. Example for Brewbase's `web` (NGINX serving static files): small memory use, tiny CPU use, lots of network. A small general-purpose or burstable instance is enough; the capacity at peak comes from running more than one copy, not from one huge machine. For `postgres` at peak: memory-hungry and disk-sensitive; choose by memory first. A good habit is **start small, measure, resize**: cloud sizes can be changed (usually with a restart).

**Burstable CPU credits.** A burstable instance is given a **baseline** share of each vCPU (for example 20 percent) that it may use continuously. While it uses less than the baseline, it **earns credits**; when a burst needs more, it **spends credits**. If the credits run out, the instance is throttled to the baseline (or, in some modes, the provider allows continued bursting and bills the extra, depending on settings, so check the documentation for your provider and instance type). This model is cheap and excellent for workloads that are idle most of the time and busy in short peaks, and a trap for workloads that need steady high CPU: they exhaust their credits and slow down mysteriously. Watch the provider's credit-balance metric for burstable instances.

**x86 versus Arm.** Most servers use x86-64 CPUs (Intel and AMD). Providers also offer instances with **Arm** CPUs, often at lower price for the same performance on suitable workloads (AWS Graviton, Azure Cobalt and Google's Axion are the providers' own Arm designs; verify current offerings). The cost of choosing Arm: software and container images must be built for the `arm64` (also called `aarch64`) architecture. Most Linux packages and many container images have Arm builds, but a few proprietary binaries do not. Check by running `uname -m` on the machine (`x86_64` or `aarch64`) and by choosing multi-architecture container images.

### 4.3 Images, marketplace images and golden images

An **image** is the template a VM boots from. Three common sources:

- **Provider images**: the cloud's own maintained images, such as Ubuntu Server 24.04 LTS or Amazon Linux 2023. They are updated regularly and are a good default.
- **Marketplace images**: images published by software vendors with their product pre-installed (a firewall, a database, a CMS). Check who publishes it, how often it is patched, and the licence cost, which may be added to the hourly price.
- **Custom or golden images**: images you build yourself, with your software and hardening already applied, so new machines start identical and fast. Tools such as Packer build them (C13).

Two lifecycle facts matter because older tutorials get them wrong. **Ubuntu 20.04's standard support ended on 31 May 2025** (DEP-40a): new work should use Ubuntu 24.04 LTS (or 22.04). **Amazon Linux 2 reached end of life on 30 June 2026** (DEP-58), and its replacement is **Amazon Linux 2023**; if you find a tutorial using Amazon Linux 2, translate the commands to Amazon Linux 2023 and expect differences (for example, `dnf` instead of `yum` as the primary package tool, and different default services). Check the end-of-support date of any image before you build on it.

### 4.4 Boot disk, data disk and ephemeral storage

A VM has up to three kinds of storage, and mixing them up loses data.

| Storage | Lifetime | Typical use | Billed |
|---|---|---|---|
| **Boot disk** (root volume) | A network-attached virtual disk created from the image; by default deleted with the VM (check the setting, providers differ) | Operating system, installed packages | For its size (GB-months) as long as it exists, running or not |
| **Data disk** | A separate network-attached disk you create and attach; it normally survives VM deletion unless you set it to delete with the VM | Databases, uploads, anything you must keep | Same: capacity, whether or not attached |
| **Ephemeral (instance) storage** | A fast disk physically attached to the host; **contents are lost** when the VM is stopped, moved to another host, or fails | Scratch space, caches, temporary files | Usually included in the instance price when the instance type has it |

The rule that follows: **keep state on a data disk or in a managed service, never on the boot disk or ephemeral disk of a VM you may replace.** Brewbase's NGINX `web` VM holds nothing precious (its content comes from the cloud-init file and the build), so it can be thrown away. A PostgreSQL VM, if you ran one yourself, needs a separate data disk and backups (C16-L14, C16-L22). Disk speed depends on the disk type and sometimes its size; look up current limits in the provider's documentation.

### 4.5 cloud-init: the bootstrapping tool

**cloud-init** is the standard first-boot configuration tool for Linux cloud images. At boot it detects where it is running, reads the **instance data** the platform provides (hostname, network settings, SSH public keys) and the **user-data** you supplied, then runs its modules. If the user-data starts with the exact first line `#cloud-config`, cloud-init treats it as a YAML configuration file. (If it starts with `#!`, cloud-init runs it as a script. A config file is preferred because it describes the end state and can be validated.)

The four modules you will use most:

| Key | What it does | Brewbase use |
|---|---|---|
| `users` | Creates users, groups, shell, sudo rights and SSH public keys | Non-root admin `brewops` with a key; password login disabled with `lock_passwd: true` |
| `packages` (with `package_update: true`) | Updates the package index, installs packages | `nginx` |
| `write_files` | Writes files with given content and permissions | The web page and the NGINX server block |
| `runcmd` | Runs commands once, late in first boot, in order | Enabling NGINX; firewall rules |

Others you will meet: `ssh_pwauth`, `timezone`, `ntp`, `apt`, `bootcmd` (early, every boot), `final_message`. The authoritative list is the cloud-init documentation for the version in your image.

**A complete example.** This is the shape of the file you build in the lab.

```yaml
#cloud-config
users:
  - name: brewops
    groups: [sudo]
    shell: /bin/bash
    sudo: "ALL=(ALL) NOPASSWD:ALL"
    lock_passwd: true
    ssh_authorized_keys:
      - ssh-ed25519 AAAA...your-public-key... brewops-lab
package_update: true
packages:
  - nginx
write_files:
  - path: /var/www/brewbase/index.html
    permissions: "0644"
    content: |
      <!doctype html>
      <html><head><title>Brewbase</title></head>
      <body><h1>Brewbase</h1></body></html>
  - path: /etc/nginx/conf.d/brewbase.conf
    permissions: "0644"
    defer: true
    content: |
      server {
          listen 80 default_server;
          listen [::]:80 default_server;
          root /var/www/brewbase;
      }
runcmd:
  - [rm, -f, /etc/nginx/sites-enabled/default]
  - [ufw, allow, "80/tcp"]
  - [ufw, --force, enable]
  - [systemctl, enable, --now, nginx]
  - [systemctl, restart, nginx]
```

Things to notice:

- The first line is exactly `#cloud-config`. Anything else and the file is not read as configuration.
- `sudo: "ALL=(ALL) NOPASSWD:ALL"` gives passwordless sudo to a user who has no password at all. It is common on cloud images; a stricter team narrows it.
- `permissions: "0644"` is **quoted**. Unquoted, YAML reads `0644` as a number and the file gets the wrong mode.
- `write_files` normally runs *before* packages are installed. A file inside a directory a package owns (`/etc/nginx/conf.d`) could be written before the package exists. `defer: true` writes the entry later, after packages (a feature of recent cloud-init releases; check the documentation for your image version).
- The Ubuntu `nginx` package enables a default site that also listens on port 80 and would answer first; the `rm` line removes it.
- `ufw` is Ubuntu's host-firewall front end. **Allow the port before you enable it.** If you need SSH through the network, allow `22/tcp` too (a Multipass VM is reached without it).

**Where cloud-init leaves evidence.** `cloud-init status --wait` blocks until first boot finishes and prints `status: done` (or `error`); `--long` adds detail. The logs are `/var/log/cloud-init.log` (its own decisions and warnings) and `/var/log/cloud-init-output.log` (output of `apt` and your `runcmd`). Before you launch, `cloud-init schema --config-file user-data.yaml` checks the file on any machine that has cloud-init, including the Ubuntu VM itself. C16-L07 teaches the detective work when a first boot fails; here you learn to write a file that does not fail.

**First boot only.** cloud-init runs most modules **once per instance**. Stopping and starting the VM does not repeat them, and changing the user-data of a VM that already booted does nothing. You change a running VM by rebuilding it from the new file (the cloud way) or with configuration management (C14). A bootstrap file describes what a *new* VM must become; it is not a change log.

### 4.6 The instance metadata service, SSRF and token-based access

A VM often needs to ask the platform about itself: its instance ID, region, tags, and the credentials of the identity attached to it. Providers answer through an **instance metadata service (IMDS)**: an HTTP endpoint at the link-local address `169.254.169.254` (AWS, Azure and Google Cloud all use it; Google also offers the name `metadata.google.internal`). It is reachable only from the VM itself, and any process on the VM can call it. Paths and required headers differ: Azure requires the header `Metadata: true`, Google requires `Metadata-Flavor: Google`, and AWS has two versions of its service. Take exact paths from current documentation.

**Why it is a security topic.** The service can hand out **temporary credentials** for the VM's identity (C16-L16). If an attacker can make your application fetch a URL of their choosing, a **server-side request forgery (SSRF)** flaw, they can make it fetch the metadata address and return the credentials. Several well-known cloud breaches followed this pattern.

**Token-based (session) access** is the defence AWS calls IMDSv2: the client first sends a `PUT` to obtain a short-lived token, then sends the token as a header on every request.

```bash
TOKEN=$(curl -s -X PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id
```

Why that helps: a typical SSRF bug lets an attacker choose the URL of a plain `GET`, not make a `PUT` with a custom header. AWS also limits how many network hops the token response may travel (the hop limit), which makes abuse from a proxy harder; it is also the first thing to check when containers on a VM cannot reach metadata. For new AWS instances, require tokens (`HttpTokens` set to `required`) and turn metadata off if the workload does not need it. Azure and Google use mandatory request headers, a weaker but real barrier; check each provider's current recommendations. Defence in depth: validate URLs your application fetches, give the VM identity only the permissions it needs, and block link-local addresses outbound where nothing needs them.

You cannot exercise a real IMDS on a Multipass VM, because there is no cloud behind it. The demonstration in section 7 uses a small **mock** server to practise the two-step call; it is a teaching mock, not a provider service.

### 4.7 Access options: SSH keys, OS-level identity login, agent-based sessions

| Method | How it works | Strength | Weakness |
|---|---|---|---|
| **SSH key pair** | Public key placed on the VM by cloud-init or the provider; you hold the private key | Simple, universal | Keys get copied and forgotten; port 22 must be open; offboarding is manual |
| **OS-level identity login** | The VM's SSH daemon consults the cloud identity system (examples: Google Cloud OS Login; Microsoft Entra ID login extension on Azure Linux VMs) so a cloud identity, with MFA, becomes a Linux account | Central control and offboarding, audit trail | Provider-specific; needs an extension and a role assignment |
| **Agent-based session, no open port** | An agent on the VM connects out to a provider service and you connect through it (examples: AWS Systems Manager Session Manager, Azure Bastion, Google Cloud Identity-Aware Proxy TCP forwarding) | No inbound port 22; sessions logged and tied to identity | Needs the agent, a permitted identity and an outbound path |

Prefer the second or third for anything beyond a lab: access is granted to a **person's identity**, not to whoever holds a file. Bastion hosts and the firewall side are in C16-L09. Whatever you pick, the SSH private key stays on your own machine; never in user-data, a repository or a chat.

### 4.8 Buying VMs: pricing options at concept level

- **On-demand**: pay by the second or hour with no commitment. Most flexible, highest per-hour price.
- **Commitments** (savings plans, reserved instances, committed-use discounts): promise steady usage for one or three years for a lower price. Fits the always-on baseline you are sure about.
- **Spot or preemptible capacity**: spare capacity at a large discount that the provider can take back at short notice. Fits interruptible batch work; wrong for the single `postgres` VM.

The habit that goes with this: make the system right on-demand, measure for weeks, then commit to what proved steady. Depth in C16-L24 and C16-L27.

### 4.9 Lifecycle states and what keeps billing

The name of a state is not a reliable guide to the bill.

| State (generic) | Compute billed? | Disks billed? | Public IPv4 address billed? |
|---|---|---|---|
| Running | **Yes** | Yes | Yes |
| **Stopped** (deallocated) | **No** (see notes) | **Yes**, boot and data disks keep their capacity | An address kept for you is usually still billed |
| **Terminated / deleted** | No | Boot disk deleted by default; data disks and snapshots may stay and bill | Separately reserved addresses bill until released |

Provider notes (hedged; confirm on the pricing page):

- AWS: a stopped instance has no instance charge, but its EBS volumes do, and since 2024 AWS charges for public IPv4 addresses per hour whether or not they are attached to a running instance.
- Azure: only the **deallocated** state stops compute charges. A VM shut down from inside the operating system can sit in a *stopped* state that is **still billed**; stop it from the portal or CLI until it shows *stopped (deallocated)*.
- Google Cloud: a stopped (TERMINATED) instance does not bill for the machine type, but disks and reserved static IP addresses do.

**Stopping a VM saves the compute line, not the storage and address lines. Deleting stops everything, but only if you also delete the disks, snapshots and addresses that survive.** C16-L25 follows that trail in a surprise-bill investigation.

## 5. Architecture and working principles

### 5.1 The first-boot sequence

Diagram C16-D04 shows what happens between your API call and the first customer request.

```mermaid
%% C16-D04 Cloud VM first boot with cloud-init
%% Used in: C16-L05. Alt text: After the API call, the platform starts the VM; cloud-init reads instance data and user-data from the metadata source, then its init, config and final stages create the user, write files, install nginx and run the commands, and finally report status done; a customer request is only answered after the service is started.
sequenceDiagram
    autonumber
    participant U as Engineer
    participant P as Cloud platform API
    participant V as VM (Ubuntu 24.04 image)
    participant C as cloud-init
    participant M as Metadata source
    U->>P: Launch VM: image, size, network, user-data file
    P->>V: Attach boot disk and network, start the VM
    V->>C: Kernel and systemd start cloud-init
    C->>M: Read instance data and user-data
    M-->>C: Hostname, SSH keys, the cloud-config user-data file
    C->>C: init stage: network up, users and SSH keys applied, ordinary write_files entries written
    C->>C: config stage: runcmd script prepared, other configuration modules
    C->>C: final stage: packages installed, deferred write_files written, runcmd commands run
    C-->>V: status: done (files in /var/log/cloud-init*.log)
    U->>V: curl http://VM/ from outside the VM
    V-->>U: Brewbase page (only if nginx listens on a non-loopback address and port 80 is open)
```

*Figure 4. Cloud VM first boot with cloud-init (C16-D04). The VM is configured by itself, from a file, after the platform has started it.*

How to read it:

1. You describe the VM in one API call: image, size, network and the user-data file.
2. The platform attaches a boot disk and network interface and starts the VM; it also makes the instance data and your user-data available through a metadata source (a network endpoint on clouds, a local seed disk on your laptop).
3. The kernel and `systemd` start cloud-init.
4. cloud-init reads the instance data and the user-data.
5. In its stages, it creates the user and key, writes files, installs packages and runs your commands. The exact stage a module runs in is documented per module and can change between versions.
6. It reports `status: done`.
7. Only then does the first request make sense, and it will only succeed if the service listens on a reachable address and the firewalls allow the port.

*Alt text: after the API call the platform starts the VM; cloud-init reads instance data and user-data, its stages configure the machine, and a customer request is answered only after the service starts.*

### 5.2 Sizing: a worked example

Brewbase's `web` VM serves a few static files. Suppose a load test shows one request uses about 0.5 ms of CPU, and the shop expects at most 200 requests per second at the lunch peak.

- CPU needed at peak: 200 x 0.5 ms = 100 ms of CPU per second = **0.1 of one vCPU**.
- Memory: NGINX with a few worker processes needs well under 256 MB; the operating system needs perhaps 400 MB. Pick **2 GB** for comfort.

One vCPU is ten times more than needed, so the smallest burstable size is enough. The VM idles most of the day, so it earns credits that it spends at lunch.

Now a worker that encodes images for 20 minutes every hour uses a full vCPU for a third of the time, about 33 percent on average. A burstable instance with a 20 percent baseline would earn credits at 20 percent and spend at 100 percent while busy, run out of credits, and be throttled to 20 percent, so the job would take roughly five times longer than expected. That workload needs a general-purpose (non-burstable) size. The arithmetic is the whole decision: **compare the average and the peak with the baseline.**

The numbers above are illustrative, not measurements. Always measure your own workload (L19 uses metrics for this).

### 5.3 How the pieces depend on each other

| If this is wrong | Then | Where you see it |
|---|---|---|
| The first line is not `#cloud-config` | The file is not treated as configuration | Console and cloud-init log |
| The YAML does not parse | All of it is ignored | One warning in the cloud-init log |
| The key in `ssh_authorized_keys` is not yours | The VM is up and you cannot log in | `Permission denied (publickey)` |
| `ufw` is enabled without `allow 80/tcp` | The service runs and the port is closed from outside | `curl` times out |
| The cloud firewall (security group) lacks port 80 | Same symptom, different place | Test from outside; L09 covers it |
| The image architecture does not match the instance family | The launch fails or binaries fail with `exec format error` | API error or `journalctl` |

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named organisations.

- **The snowflake web server.** For two years one hand-built VM serves the Brewbase site. When its disk fails nobody remembers which packages or which NGINX tweaks were installed. The team writes the cloud-init file from what they can recover, and the next failure costs ten minutes instead of two days.
- **The burst that stopped bursting.** A reporting job on a small burstable instance runs fine for the first week of a month and then crawls. The credit balance metric shows it hit zero. The team moves the job to a general-purpose size and keeps the burstable size for the idle web server.
- **The stopped VM that still cost money.** A developer stops a test VM "to save money" and forgets it. A month later the bill still shows the disks and a public IPv4 address. The cleanup rule becomes: delete test VMs, their disks and their addresses, and tag everything with an expiry (C16-L04).
- **The metadata credential leak.** An image-fetching feature accepts any URL. A tester enters the metadata address and receives the instance's temporary credentials in the response. The fixes: enforce token-based metadata access, allow-list the hosts the feature may fetch, and give the VM identity far fewer permissions.

## 7. Technical demonstration

Commands marked **VM** run inside an Ubuntu 24.04 VM (Multipass or any image with cloud-init). Commands marked **any** run on Linux, macOS or Git Bash on Windows with Python 3 and PyYAML. Outputs marked *recorded* were produced on the author's machine (Windows Git Bash, CPython 3.13, PyYAML); outputs marked *illustrative* are hand-written examples that were not captured from a real VM.

### 7.1 Create a key and generate the user-data (any)

```bash
ssh-keygen -t ed25519 -N "" -C brewops-lab -f ./id_lab -q
sed "s|@PUBKEY@|$(cut -d' ' -f1,2 id_lab.pub)|" user-data.template.yaml > user-data.yaml
head -3 user-data.yaml
```

Flags: `-t ed25519` is a modern key type, `-N ""` sets an empty passphrase (acceptable for a throwaway lab key only; use a passphrase for real keys), `-C` adds a comment. The `sed` command replaces the `@PUBKEY@` placeholder with the public half. Expected first lines:

```text
#cloud-config
users:
  - name: brewops
```

### 7.2 Validate before you launch (any, and VM)

The lab ships a small offline validator that checks the points a first boot depends on:

```bash
python3 validate_userdata.py user-data.yaml id_lab.pub   # the lab copies it next to your file
```

Output *recorded* from the solution file:

```text
PASS first line is #cloud-config
PASS user-data parses as YAML
PASS user brewops exists, is not root, has password login locked
PASS user brewops authorises the key in id_lab.pub
PASS nginx is in packages
PASS Brewbase page is written to /var/www/brewbase/index.html
PASS nginx server block listens on port 80, not only on loopback
PASS every permissions value is a quoted string
PASS the default nginx site is removed
PASS firewall allows 80/tcp (and at most 22/tcp) and is enabled after the allow rules
PASS nginx is enabled and started
PASS no private key or password in the file
```

It is not cloud-init. On a machine that has cloud-init (the VM), add the real check:

```bash
cloud-init schema --config-file user-data.yaml
```

Illustrative output: `Valid schema user-data.yaml`. A schema error names the key and the problem.

### 7.3 Launch a local VM from the file (any with Multipass)

```bash
multipass launch 24.04 --name brewbase-web --cpus 1 --memory 1G --disk 8G --cloud-init user-data.yaml
multipass exec brewbase-web -- cloud-init status --wait
multipass info brewbase-web | grep -i ipv4
```

`launch 24.04` takes the Ubuntu 24.04 image; `--cloud-init` passes your file as user-data. Illustrative output of the wait command: `status: done`. Then test **from outside the VM**:

```bash
curl -s http://IP_FROM_MULTIPASS_INFO/ | grep Brewbase
```

Expected: `<html><head><title>Brewbase</title></head>` (the page text you wrote). Multipass is available for Linux, macOS and Windows; on Windows it needs Hyper-V or VirtualBox. Check the current Multipass documentation for installation.

### 7.4 Read the evidence (VM, illustrative)

```bash
multipass exec brewbase-web -- sudo tail -5 /var/log/cloud-init-output.log
multipass exec brewbase-web -- systemctl is-active nginx
multipass exec brewbase-web -- ss -ltn
multipass exec brewbase-web -- sudo ufw status
```

You should see `active`, listeners on `0.0.0.0:80` and `[::]:80`, and a `ufw` table that allows `80/tcp`.

### 7.5 Practise token-based metadata with a mock (any)

The lab folder contains `mock_imds.py`, a short Python server on `127.0.0.1:8169` that behaves like the AWS token flow: `GET` without a token returns 401; a `PUT` to `/latest/api/token` returns a token; a `GET` with the token returns an instance ID. It is a mock, not AWS.

```bash
python3 mock_imds.py &
curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:8169/latest/meta-data/instance-id
TOKEN=$(curl -s -X PUT http://127.0.0.1:8169/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://127.0.0.1:8169/latest/meta-data/instance-id
kill %1
```

Output *recorded*:

```text
401
i-0mockmockmock0001
```

The unauthenticated request is refused; the two-step flow works. A plain-`GET` SSRF bug could not have got the answer.

## 8. Hands-on lab

**Lab C16-LAB05: Bootstrap Brewbase web with cloud-init on a local VM** (about 120 minutes, `partial` automation: the file, key, validation and mock-metadata steps run anywhere with Bash and Python; launching the VM needs Multipass or another local hypervisor and cannot run in CI). Cost: free. No cloud account.

You will:

1. Run `setup.sh`: it creates a throwaway key pair and a starter `user-data.yaml` with marked gaps.
2. Complete the file: the `brewops` user, `nginx`, the page, a server block that listens on port 80, removal of the default site, and a firewall that opens only port 80.
3. Run the validator (`bash check.sh`) until every line is `PASS`.
4. Launch the VM with Multipass, wait for `status: done`, and `curl` the page from your computer.
5. Run the mock metadata exercise.
6. Answer the sizing and billing questions in `notes.md`.
7. Delete the VM (`cleanup.sh`).

The same `user-data.yaml` is reused unchanged in C16-LAB12, on a real cloud VM. Full steps, expected output, troubleshooting and cleanup are in `labs/LAB05_Bootstrap_Brewbase_Web_With_Cloud_Init_On_A_Local_VM/README.md`.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Configuring the VM by hand over SSH "just this once" | The result cannot be reproduced | Put the change in the user-data and rebuild |
| `permissions: 0644` without quotes | YAML reads an octal number and the file gets the wrong mode | Quote it: `"0644"` |
| Tabs in YAML | YAML forbids them | Use spaces; show whitespace in the editor |
| First line is `# cloud-config` (with a space) or has a leading blank line | cloud-init does not recognise the file | Exactly `#cloud-config` on line 1 |
| Enabling `ufw` before allowing the port (or SSH) | The firewall closes the door you need | Allow first, enable last |
| Editing user-data of a booted VM and expecting a change | Most modules run once per instance | Rebuild the VM from the new file |
| Choosing a burstable size for a steady, busy workload | Credits run out, CPU is throttled | Compare average CPU with the baseline; use general purpose |
| Choosing an Arm size and an x86-only binary | `exec format error` | Check `uname -m`; use multi-architecture images |
| Putting a private key or password in user-data | It is readable via the metadata service and the provider's configuration view | Public keys only; secrets belong in a secrets service (C16-L16) |
| Stopping a VM and thinking the bill stops | Disks and addresses still bill | Delete what you do not need; check each line |
| Leaving IMDS open to any request style | SSRF can steal credentials | Require tokens; limit hop count; least-privilege identity |
| Using an old tutorial for Ubuntu 20.04 or Amazon Linux 2 | Both are past end of support (DEP-40a, DEP-58) | Use Ubuntu 24.04 or Amazon Linux 2023 |

## 10. Best practices

- **Describe, do not hand-craft.** Every VM comes from a reviewed file in version control.
- **Keep first boot small.** Long procedures belong in a golden image (C13) or configuration management (C14).
- **Validate before launch**: YAML check, `cloud-init schema`, and an external test after launch.
- **Use a non-root user with a key**, lock the password and prefer identity-based or agent-based access in real environments.
- **Open only what the service needs**, at the host firewall and in the cloud firewall.
- **Size from a profile, measure, then resize**; watch the credit balance on burstable sizes.
- **Keep state off the boot disk**; state lives on a data disk or in a managed service.
- **Require token-based metadata access** where the provider offers it and grant the VM identity the least privilege.
- **Tag and expire** everything you create, and delete disks and addresses with the VM.
- **Check image support dates** before building on an image.

## 11. Knowledge check

Answers are in `exercises/L05_answers.md`.

1. **(Multiple choice)** Which first line makes cloud-init treat user-data as a configuration file? (a) `#!/bin/bash` (b) `#cloud-config` (c) `--- cloud` (d) `# config`
2. **(Multiple choice)** A web server is idle 22 hours a day and busy for two lunchtime hours. Which family fits best? (a) Memory optimised (b) GPU (c) Burstable (d) Storage optimised
3. **(Conceptual)** Explain how burstable CPU credits work, and what happens to a workload that needs 60 percent CPU all day on an instance with a 20 percent baseline.
4. **(Conceptual)** Explain why a token-based metadata service is safer than one that answers any plain `GET`, and name a defence that does not rely on the metadata service at all.
5. **(Scenario)** You stop a test VM with a 50 GB boot disk and a reserved public IPv4 address on a Friday. What continues to be billed over the weekend, and what do you do to stop all billing?
6. **(Scenario)** The VM from your user-data boots, `cloud-init status` says `done`, and `curl` from your laptop times out. Name three things to check in order.
7. **(Practical)** Write a `runcmd` fragment that allows port 80 and turns the firewall on without locking you out. State which port you must also allow if you use SSH over the network.
8. **(Conceptual)** Compare SSH keys, OS-level identity login and agent-based sessions for administering a production VM. Which would you choose and why?

## 12. Practical assignment

**Assignment: a Brewbase worker VM profile and a second bootstrap file.**

Brewbase's Python `worker` consumes order events. In a new file `worker-user-data.yaml` and a one-page `worker-sizing.md`:

1. Write a cloud-init file that creates a non-root user `brewops` with your public key; installs `python3` and `python3-venv`; writes `/opt/brewbase/worker.py` (a script that prints `worker started` and sleeps in a loop) and a systemd unit `/etc/systemd/system/brewbase-worker.service` that runs it as `brewops`; enables and starts the unit; and installs no inbound firewall rules except SSH (`22/tcp`).
2. In `worker-sizing.md`: state the workload profile (assume 5 orders per second at peak, 10 ms of CPU per order, 80 MB of memory), compute the CPU needed, choose a family and a size class with the reason, and say whether a burstable size is suitable and why.
3. In the same file give the monthly-cost shape of the VM in each state (running, stopped, deleted), naming disks and the public address.

**Acceptance criteria (testable):**

- `python3 validate_userdata.py` (extended by you, or use `cloud-init schema`) reports the file as valid YAML with first line `#cloud-config`.
- The file contains a non-root user with an SSH key, the two packages, both `write_files` entries and a `runcmd` that enables the unit.
- No password, private key or other secret appears in the file.
- `worker-sizing.md` contains the arithmetic (5 x 10 ms = 50 ms of CPU per second = 0.05 vCPU) and a justified family choice.
- The billing table distinguishes compute, disk and address for the three states.

Hints are in `exercises/L05_hints.md`; the reference solution is in `exercises/L05_solution.md`.

## 13. Lesson summary

- A cloud VM is an image, a size, disks, a network interface, an identity and user-data, all requested through one API call.
- Choose a family and size from a workload profile; burstable instances are cheap for idle-then-busy work and throttle under sustained load.
- Images come from the provider, a marketplace or your own golden-image builds; check end-of-support dates.
- Keep state on data disks or managed services; ephemeral disks are lost.
- cloud-init configures a new VM at first boot from a `#cloud-config` file using `users`, `packages`, `write_files` and `runcmd`, and leaves its evidence in `/var/log/cloud-init*.log`.
- The instance metadata service hands out identity information and credentials; token-based access and least privilege reduce SSRF risk.
- Prefer identity-based and agent-based access to bare SSH keys.
- Stopping a VM stops compute billing but not disks or reserved addresses; deleting is the only full stop, together with its leftovers.

## 14. Further learning

Optional. This lesson is complete without these.

- [Tech Fundamentals (Adrian Cantrill)](https://learn.cantrill.io/p/tech-fundamentals) (Adrian Cantrill, learn.cantrill.io): free background on operating systems and networking behind VMs.
- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the performance and cost pillars discuss right-sizing and compute choices.
- [Google Cloud Architecture Center](https://docs.cloud.google.com/architecture) (Google Cloud): reference architectures that start from VM-based deployments.
