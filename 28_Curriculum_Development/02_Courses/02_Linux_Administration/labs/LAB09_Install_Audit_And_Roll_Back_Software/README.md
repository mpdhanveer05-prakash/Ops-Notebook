# C02-LAB09 Install, audit and roll back software

> Lesson: [C02-L09 Package management with apt and dnf](../../lessons/L09_Package_Management_With_Apt_And_Dnf.md) · Tier: `local-vm` · Cost: free · About 50 minutes · Status: draft

## Objective

On ubu1 and rocky1: install NGINX from the distribution repository, add one vendor repository (Kubernetes, `pkgs.k8s.io`) with its signing key in the current format and install `kubectl`, find which package owns `/usr/sbin/sshd`, pin `kubectl`, and enable automatic security updates. On rocky1, also upgrade `kubectl` and undo the upgrade with `dnf history`.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS) and rocky1 (Rocky Linux 9) from C02-L02, with internet access through the NAT network. Free. Needs `sudo`. Downloads are small (nginx and kubectl, a few tens of MB). Take a snapshot of each VM first if you want to repeat the lab from scratch.

## Prerequisites

- C02-L09 read, especially 4.3-4.5 (apt and keys), 4.6-4.7 (dnf), 4.10 (holds and rollback) and 4.11 (automatic updates).
- The course `labs` folder on both VMs (for example `~/c02-labs`).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| apt / dpkg | 2.7 / 1.22 (Ubuntu 24.04) | |
| dnf / rpm | 4 / 4.16 (Rocky 9) | dnf5 is not used on Rocky 9 |
| Kubernetes package repository | `pkgs.k8s.io`, stream **v1.36**, tested version **1.36.0** | Set in `files/lab09-common.sh`; if v1.36 is out of support when you read this, change both values to a supported stream (see [kubernetes.io/releases](https://kubernetes.io/releases/)) |
| unattended-upgrades / dnf-automatic | from the distributions | |
| curl, gpg | from the distributions | `setup.sh` installs them if missing |

## What you will build (sketch)

```text
ubu1                                              rocky1
/etc/apt/sources.list.d/ubuntu.sources            /etc/yum.repos.d/rocky*.repo (baseos, appstream, extras)
/etc/apt/sources.list.d/kubernetes.sources  ◄──►  /etc/yum.repos.d/kubernetes.repo  (gpgcheck=1, gpgkey)
   Signed-By: /etc/apt/keyrings/kubernetes-v1.36.gpg
nginx (Ubuntu archive)                            nginx (AppStream)
kubectl 1.36.N  [apt-mark hold]                   kubectl 1.36.N → undo → 1.36.0  [versionlock]
20auto-upgrades: "1" "1"                          automatic.conf: security / yes; dnf-automatic.timer
answers.txt: sshd_package=...                     answers.txt: sshd_package=...
```

## Steps

### Step 1: set up (each VM)

```bash
cd ~/c02-labs/LAB09_Install_Audit_And_Roll_Back_Software
sudo bash setup.sh
```

The script records which packages are already installed (so cleanup removes only what you add), installs `curl`, `gpg` and `openssh-server` if missing, creates `answers.txt` and prints the task list.

### Step 2 (ubu1): install nginx and read where it comes from

```bash
sudo apt update
apt policy nginx | head -n 8
sudo apt install -y nginx
systemctl is-active nginx
```

**Expected:** a candidate from `noble-updates`/`noble-security` (and the release version from `noble`), then `active`. **Why:** `apt policy` is your audit tool: it shows every version and its origin.

### Step 3 (ubu1): add the Kubernetes repository the current way

Follow lesson section 7.2 exactly: key into `/etc/apt/keyrings/kubernetes-v1.36.gpg` with `gpg --dearmor`, mode `644`, and a deb822 file `/etc/apt/sources.list.d/kubernetes.sources` with `Signed-By`. Then:

```bash
sudo apt update 2>&1 | grep -E 'pkgs.k8s.io|^W:|^E:'
sudo apt install -y kubectl
apt policy kubectl | head -n 6
```

**Expected:** `Get:... https://pkgs.k8s.io/core:/stable:/v1.36/deb  InRelease` with no `W:` or `E:` lines, and the installed version marked `***` with `pkgs.k8s.io` as its origin. **Why:** the key is trusted only for this repository; nothing touches the global keyring.

### Step 4 (both): who owns /usr/sbin/sshd?

Use the low-level tool of each distribution (lesson 4.9) and write the **package name** (without version) into `answers.txt`:

```text
sshd_package=<package name>
```

### Step 5 (ubu1): hold kubectl and enable automatic security updates

```bash
sudo apt-mark hold kubectl
apt-mark showhold
cat /etc/apt/apt.conf.d/20auto-upgrades
```

If `20auto-upgrades` is missing or not `"1"`/`"1"`, run `sudo dpkg-reconfigure -plow unattended-upgrades` (answer Yes) or write the two lines from lesson 4.11. Confirm with `apt-config dump | grep Periodic`.

### Step 6 (rocky1): nginx and the repository

```bash
sudo dnf install -y nginx
```

Create `/etc/yum.repos.d/kubernetes.repo` as in lesson section 7.4, then install the team's tested version and accept the key after reading its fingerprint:

```bash
dnf list --showduplicates kubectl | tail -n 3
sudo dnf install kubectl-1.36.0
```

### Step 7 (rocky1): upgrade, then undo

```bash
sudo dnf upgrade -y kubectl
rpm -q kubectl
dnf history list kubectl
sudo dnf history undo last -y
rpm -q kubectl
dnf history list kubectl
```

**Expected:** the version goes up, then back to `1.36.0`; the history shows `Install`, `Upgrade` and `Downgrade` transactions for kubectl. **Why:** `undo` reverses a transaction precisely, provided the old version is still in a repository.

### Step 8 (rocky1): lock it and enable automatic security updates

```bash
sudo dnf install -y python3-dnf-plugin-versionlock
sudo dnf versionlock add kubectl
sudo dnf install -y dnf-automatic
```

Edit `/etc/dnf/automatic.conf`: `upgrade_type = security`, `apply_updates = yes`. Then `sudo systemctl enable --now dnf-automatic.timer`.

### Step 9: check (each VM)

```bash
sudo bash check.sh
```

Example on rocky1:

```text
PASS answers.txt: /usr/sbin/sshd belongs to openssh-server
PASS nginx is installed
PASS repository definition /etc/yum.repos.d/kubernetes.repo exists
PASS baseurl points at pkgs.k8s.io v1.36
PASS gpgcheck=1
PASS gpgkey is set
PASS kubectl is at the tested version 1.36.0
PASS dnf history shows the upgrade was undone (a Downgrade transaction)
PASS kubectl is versionlocked
PASS dnf-automatic is installed
PASS upgrade_type = security
PASS apply_updates = yes
PASS dnf-automatic.timer is enabled
All checks passed.
```

On ubu1 the list checks the `.sources` file, `Signed-By` and key file, the absence of `apt.kubernetes.io` and of a Kubernetes key in `trusted.gpg.d`, that kubectl came from pkgs.k8s.io, the hold, and both `APT::Periodic` settings.

## Validation

`check.sh` reads the real state: the repository files, `apt-cache policy`, `apt-mark showhold`, `apt-config dump`, `rpm -q`, `dnf history`, `dnf versionlock list`, `automatic.conf` and `systemctl is-enabled`. `solution.sh` is the reference solution for both distributions.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `NO_PUBKEY` for pkgs.k8s.io | Key file missing, wrong path in `Signed-By`, or not readable | `ls -l /etc/apt/keyrings/`; mode `644`; compare the path |
| `Malformed entry 1 in sources file` | Typo in a field name, or `Components:` given for the flat repository | Compare with lesson 7.2; `Suites: /` and no `Components` |
| `does not have a Release file` / 404 | Wrong URL, or the v1.36 stream was retired | Check the URL; update `K8S_MINOR`/`K8S_TESTED` in `files/lab09-common.sh` to a supported stream |
| `No match for argument: kubectl-1.36.0` | Repository disabled or wrong stream | `dnf repolist`; check `baseurl` |
| `dnf history undo` fails: package not available | The old version is not in any enabled repository | Confirm with `dnf list --showduplicates kubectl` |
| Check says kubectl is not versionlocked | Plugin missing, or lock added before the undo with a different version | `dnf versionlock list`; delete and re-add after the undo |
| `Could not get lock` on ubu1 | unattended-upgrades is running | Wait a minute; do not delete lock files |

## Cleanup

```bash
sudo bash cleanup.sh
sudo bash check.sh --cleaned
```

Cleanup removes the Kubernetes repository, key and kubectl, removes nginx, unattended-upgrades or dnf-automatic only if the lab installed them, restores the automatic-update settings it found, and deletes `answers.txt`. If you want to keep automatic updates on (recommended), re-enable them afterwards.

## Stretch goals

1. On ubu1, roll nginx back to the release version from `noble` with `apt install nginx=VERSION` (versions from `apt policy nginx`), then upgrade again. What does `/var/log/apt/history.log` record?
2. On rocky1, enable CRB and EPEL and install `htop`. Which repository does `dnf info htop` name?
3. Write a deb822 file with `Enabled: no` for the Kubernetes repository and show that `apt update` no longer contacts it.
4. Run `sudo unattended-upgrade --dry-run --debug` on ubu1 and find the line that lists the allowed origins.
