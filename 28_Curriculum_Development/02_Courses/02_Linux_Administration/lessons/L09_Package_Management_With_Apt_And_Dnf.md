---
id: C02-L09
course: C02
module: C02-M4
title: Package management with apt and dnf
level: beginner
type: hands-on
estimated_minutes: 135
prerequisites: [C02-L06]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02)", "rocky1: Rocky Linux 9 (C02-L02)", "apt 2.7 and dpkg 1.22 (Ubuntu 24.04)", "dnf 4 and rpm 4.16 (Rocky 9)", "unattended-upgrades (Ubuntu)", "dnf-automatic and python3-dnf-plugin-versionlock (Rocky)", "curl and gpg", "Kubernetes community package repository pkgs.k8s.io (kubectl v1.36 stream) as the example vendor repository"]
diagrams: [C02-D06]
labs: [C02-LAB09]
browser: {runtime: linux, mode: practice}
deprecations: [DEP-45]
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Package management with apt and dnf

## 1. Lesson introduction

A Brewbase server needs a web server, a monitoring agent, the command-line tool for the team's Kubernetes cluster, and every security fix the distribution publishes, on both Ubuntu and Rocky. Six months later an auditor asks three questions: which version of everything is installed, where did each package come from, and how do you know it was not tampered with? The next week a routine upgrade breaks a tool and the team needs yesterday's version back in minutes.

Downloading programs from websites and copying them into place cannot answer any of those questions. A **package manager** can. It installs software from **repositories** whose content is cryptographically signed, works out and installs dependencies, records every file it places, upgrades everything with one command, and keeps a history you can undo.

The two families you meet at work use different tools for the same ideas: **apt** with `.deb` packages on Debian and Ubuntu, and **dnf** with `.rpm` packages on RHEL, Rocky, AlmaLinux, Fedora and Amazon Linux 2023. This lesson teaches both side by side, including the parts tutorials often get wrong because they changed recently: how third-party repositories are trusted (no more `apt-key`), the new deb822 repository files on Ubuntu 24.04, and why repository addresses go stale.

**The problem this lesson solves:** without a package manager used properly, servers drift, security fixes are missed, nobody can say what is installed or where it came from, and a bad upgrade has no undo. With it, installing, auditing, pinning, rolling back and patching become routine commands you can also automate.

## 2. Prerequisites

- You can use `sudo` and understand why installing software needs root ([C02-L06](L06_Users_Groups_And_Sudo.md)).
- You know what dependencies, shared libraries and services are, in outline ([C01-L09](../../01_IT_Fundamentals/lessons/L09_Applications_And_Services_How_Software_Runs.md), sections 4.3 and 4.5).
- ubu1 and rocky1 from C02-L02, with internet access through the NAT network.

**Self-check:**
1. Why is copying a program binary from another server a poor way to install it?
2. What does `sudo` change about the command it runs?
3. In C02-L02 you ran `apt update && apt upgrade` and `dnf upgrade`. What do you think `apt update` downloads?

## 3. Learning objectives

After this lesson you will be able to:

1. **Install, upgrade, remove and query** packages with `apt` and `dpkg` on Ubuntu, and `dnf` and `rpm` on Rocky.
2. **Add** a third-party repository with a signed key in the current format, and **explain** why `apt-key` is no longer used.
3. **Identify** which package owns a file and which package provides a missing command.
4. **Hold** or **roll back** a package, and **configure** automatic security updates on both distributions.

## 4. Conceptual explanation

### 4.1 Packages, repositories, dependencies and metadata

A **package** is an archive that contains a program's files (binaries, libraries, configuration, documentation, systemd units) plus **metadata**: name, version, architecture, description, the list of **dependencies** (other packages it needs), conflicts, and **maintainer scripts** that run before or after installation (to create a user, enable a service, update a cache).

| | Debian/Ubuntu | RHEL/Rocky |
|---|---|---|
| Package format | `.deb` | `.rpm` |
| Low-level tool (installs one file, no dependency resolution, no download) | `dpkg` | `rpm` |
| High-level tool (repositories, dependencies, downloads, upgrades) | `apt` (and the older `apt-get`/`apt-cache`) | `dnf` (`yum` is a compatibility name for it on Rocky 9) |
| Database of installed packages | `/var/lib/dpkg/` | `/var/lib/rpm/` |
| Package name example | `nginx_1.24.0-2ubuntu7.1_amd64.deb` | `nginx-1.20.1-14.el9.x86_64.rpm` |

The version numbers in the example names are illustrations; your mirrors will have newer ones.

A **repository** is a web (or local) directory that holds packages plus an **index** describing all of them. The distribution's own repositories are maintained by its security and packaging teams; vendors (Docker, PostgreSQL, Kubernetes, NGINX Inc.) publish their own.

**Version strings.** Both families write `upstream-version` plus a packaging revision: `1.24.0-2ubuntu7.1` means upstream nginx 1.24.0, Debian revision 2, Ubuntu's seventh change, first update. `1.20.1-14.el9` means upstream 1.20.1, package release 14, built for Enterprise Linux 9. Distributions **backport** security fixes into the version they shipped instead of jumping to the newest upstream release, so "nginx 1.24 on Ubuntu 24.04" can be fully patched even though nginx.org has newer releases. Judge security by the package version and the distribution's advisories, not by the upstream number alone.

### 4.2 How a package manager decides what to do

1. It reads the **repository definitions** to learn where to look.
2. It downloads (or uses a cached copy of) each repository's **metadata**, and checks the metadata's **signature** with that repository's public key. Unsigned or wrongly signed metadata is rejected.
3. For the packages you named, it chooses a **candidate version** (normally the highest available, adjusted by priorities and pins), then **resolves dependencies** recursively into a **transaction**: a list of installs, upgrades and removals that leaves every package's dependencies satisfied.
4. It shows the transaction and asks for confirmation (`-y` answers yes).
5. It downloads the packages and checks each one against the checksums in the signed metadata (dnf also checks each package's own signature when `gpgcheck=1`).
6. It hands the files to `dpkg` or `rpm`, which unpack them, run the maintainer scripts and update the database.

Diagram C02-D06 in section 5 shows this flow.

### 4.3 apt on Ubuntu 24.04

**Refresh the index, then act.** `apt` works from a local copy of the repository indexes, which `apt update` refreshes. Install and upgrade commands use whatever the last `apt update` downloaded, so run it first.

| Command | What it does |
|---|---|
| `sudo apt update` | Download fresh indexes from every configured repository; prints how many packages can be upgraded |
| `apt list --upgradable` | Show what would be upgraded |
| `sudo apt upgrade` | Upgrade installed packages; may install new dependencies, **never removes** packages |
| `sudo apt full-upgrade` | Upgrade and also remove packages if needed to resolve changed dependencies (used for bigger transitions) |
| `sudo apt install PKG [PKG...]` | Install packages and their dependencies; `PKG=VERSION` installs a specific version |
| `sudo apt remove PKG` | Remove the package, **keep** its configuration files in `/etc` |
| `sudo apt purge PKG` | Remove the package **and** its configuration files |
| `sudo apt autoremove` | Remove dependencies that were installed automatically and are no longer needed |
| `apt show PKG` | Metadata: version, dependencies, size, description, origin |
| `apt policy PKG` (same as `apt-cache policy`) | Installed version, candidate, and every available version with its repository and priority |
| `apt-cache depends PKG` / `apt-cache rdepends PKG` | What it needs / what needs it |
| `apt search WORD` | Search names and descriptions |

`apt` is designed for people (progress bars, colours) and warns that its output is not stable for scripts; in scripts use `apt-get` and `apt-cache`, which accept the same main commands, with `DEBIAN_FRONTEND=noninteractive` so that no package asks questions.

**dpkg** queries what is actually installed:

| Command | What it does |
|---|---|
| `dpkg -l [PATTERN]` | List installed packages; the first column `ii` means desired=install, status=installed; `rc` means removed but configuration remains |
| `dpkg -L PKG` | List the files a package installed |
| `dpkg -S /path/to/file` | Which package owns this file |
| `dpkg -s PKG` | Status and metadata of an installed package |
| `sudo dpkg -i file.deb` | Install a local `.deb` (no dependency resolution: prefer `sudo apt install ./file.deb`) |

**Ubuntu specifics you will notice.** Ubuntu 24.04 publishes some updates gradually ("phased updates"): `apt upgrade` may say that some upgrades "have been deferred due to phasing"; they arrive within days and need no action. On servers, the `needrestart` tool runs after upgrades and lists (or restarts) services still using old libraries. Mixing a snap and a `.deb` of the same program is confusing; know which one you run (`command -v`, `snap list`).

### 4.4 Repository definitions on Ubuntu 24.04: deb822 `.sources` files

Older Ubuntu releases listed repositories one per line in `/etc/apt/sources.list`:

```text
deb http://archive.ubuntu.com/ubuntu jammy main restricted universe multiverse
```

Ubuntu 24.04 moved the distribution's own repositories to `/etc/apt/sources.list.d/ubuntu.sources`, in the **deb822** format: blocks of `Field: value` lines, one block per group of repositories. `/etc/apt/sources.list` is left with only a comment pointing there. A typical file on an amd64 server:

```text
Types: deb
URIs: http://archive.ubuntu.com/ubuntu/
Suites: noble noble-updates noble-backports
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg

Types: deb
URIs: http://security.ubuntu.com/ubuntu/
Suites: noble-security
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
```

| Field | Meaning |
|---|---|
| `Types` | `deb` (binary packages) and/or `deb-src` (source) |
| `URIs` | Base address of the repository (your installer may have chosen a country mirror; ARM machines use `ports.ubuntu.com`) |
| `Suites` | Release codename and pockets: `noble` (as released), `noble-updates`, `noble-security`, `noble-backports` |
| `Components` | `main` (Canonical-supported free software), `restricted`, `universe` (community-maintained), `multiverse` (non-free) |
| `Signed-By` | The **only** key file allowed to sign this repository |
| `Enabled: no` | (optional) Disable a block without deleting it |

Both formats still work; one-line `.list` files in `sources.list.d/` are read too. New repositories you add should use a `.sources` file.

**What changed (older tutorials):** commands such as `add-apt-repository` writing `.list` files, and lines without `signed-by`, still appear in many guides. The part that matters is the key handling, next.

### 4.5 Trusting a third-party repository: keyrings and `signed-by`

A repository is trusted because its metadata is signed with an OpenPGP key whose public half you installed. **Which** keys may sign **which** repository is the security question.

The old way, `curl ... | sudo apt-key add -`, put every vendor's key into one global keyring (`/etc/apt/trusted.gpg` or `trusted.gpg.d/`). apt then trusted **every** key for **every** repository: a key from a small vendor could sign packages that replace `openssh-server` from Ubuntu's own repository. `apt-key` was therefore deprecated; Ubuntu 24.04 still ships it but prints a warning, and Debian 13 no longer ships it at all. Old-style instructions break on new releases.

The current way:

1. Download the vendor's public key into **`/etc/apt/keyrings/`** (a directory for locally added keys; `/usr/share/keyrings/` is for keys installed by packages). Keep it readable by everyone (`644`), because apt reads it as an unprivileged user.
2. Reference it from the repository's definition with **`Signed-By:`** (deb822) or `[signed-by=...]` (one-line format), so this key is trusted **only** for this repository.
3. Verify the key's fingerprint against the vendor's documentation when it matters.

apt accepts binary keyrings (`.gpg`) and, in `Signed-By`, ASCII-armoured keys (`.asc`). Many vendors' instructions convert to binary with `gpg --dearmor`, which works everywhere, so this lesson does the same.

### 4.6 dnf and rpm on Rocky 9

dnf combines the "update" and "act" steps: it refreshes metadata automatically when its cache is older than the configured expiry, so there is no separate `dnf update` step to remember (`dnf update` is just another name for `dnf upgrade`).

| Command | What it does |
|---|---|
| `sudo dnf upgrade` | Upgrade everything (`--security` limits it to packages with security advisories) |
| `sudo dnf install PKG` / `PKG-VERSION` | Install, or install a specific version |
| `sudo dnf remove PKG` | Remove (dnf also removes dependencies nothing else needs, by default) |
| `dnf info PKG` | Metadata, like `apt show` |
| `dnf list installed` / `dnf list --showduplicates PKG` | Installed packages / every available version |
| `dnf repolist` (`--all`) | Enabled (all) repositories |
| `dnf provides PATH-OR-COMMAND` | Which package (installed or not) provides a file or command |
| `dnf history` / `dnf history info N` | Every transaction, with ID, command, date and changes |
| `sudo dnf history undo N` | Reverse transaction N (an upgrade becomes a downgrade) |
| `dnf updateinfo list --security` | Security advisories that apply to this machine |

**rpm** queries the database directly:

| Command | What it does |
|---|---|
| `rpm -qa` | All installed packages |
| `rpm -qi PKG` | Information about an installed package |
| `rpm -ql PKG` | Files it installed |
| `rpm -qf /path/to/file` | Which package owns this file |
| `rpm -q --changelog PKG` | Packaging changelog, useful to find which CVEs were fixed |

**dnf versions.** Rocky Linux 9 (like RHEL 9 and RHEL 10) uses dnf 4. Fedora switched to a rewritten **dnf5** in Fedora 41; you will meet it in Fedora-based tutorials and its commands are mostly the same, but options such as `config-manager` changed. Check with `dnf --version` before following a guide.

### 4.7 Repositories on Rocky: BaseOS, AppStream, CRB, EPEL

Repository definitions are INI-style files in **`/etc/yum.repos.d/*.repo`**:

```ini
[kubernetes]
name=Kubernetes v1.36
baseurl=https://pkgs.k8s.io/core:/stable:/v1.36/rpm/
enabled=1
gpgcheck=1
gpgkey=https://pkgs.k8s.io/core:/stable:/v1.36/rpm/repodata/repomd.xml.key
```

`gpgcheck=1` makes dnf verify each package's signature against the key(s) in `gpgkey`; the first time, dnf shows the key's fingerprint and asks you to import it (`-y` accepts). Imported keys live in the rpm database (`rpm -qa gpg-pubkey*`). On RHEL-family systems the key is tied to the repositories that list it, so the "one key trusts everything" problem of `apt-key` does not arise in the same way.

Rocky 9 ships with:

| Repository | Content |
|---|---|
| **BaseOS** | The core operating system |
| **AppStream** | Applications, languages and databases, some in several versions ("module streams", deprecated in RHEL 10) |
| **extras** | Extra packages, including `epel-release` |
| **CRB** (CodeReady Builder, disabled by default) | Development libraries that some EPEL packages need |

**EPEL** (Extra Packages for Enterprise Linux) is a Fedora-project repository of additional packages built for EL9 (for example `htop`, `fail2ban`). Enable it with:

```bash
sudo dnf config-manager --set-enabled crb   # config-manager comes from dnf-plugins-core
sudo dnf install -y epel-release
```

`dnf config-manager --add-repo URL` downloads a vendor's `.repo` file into place; `--set-enabled` / `--set-disabled` switch repositories on and off.

### 4.8 Vendor repositories move: pkgs.k8s.io

Repository addresses and keys are not permanent. The Kubernetes project ran its packages from Google-hosted `apt.kubernetes.io` and `yum.kubernetes.io` for years. In August 2023 it introduced community-owned **`pkgs.k8s.io`**, froze the old repositories on 2023-09-13 and removed them in March 2024 (DEP-45). Every server and every tutorial with the old line broke with "404" or "NO_PUBKEY" errors. The new layout also has **one repository per minor version** (`/core:/stable:/v1.36/`), so a server never jumps to a new minor release by accident.

Lessons for every vendor repository:

- Keep the repository definition in version control (C14 automates this), with the date and the source URL of the instructions.
- Expect to change it at least once per year for fast-moving projects.
- When `apt update` or `dnf` reports a failing repository, read which one: a dead third-party repository blocks nothing else, but its error hides in long output.

The lab uses pkgs.k8s.io as its example vendor repository, with the v1.36 stream that was current when this lesson was written. Check [the Kubernetes releases page](https://kubernetes.io/releases/) and use a supported minor version.

### 4.9 Which package owns a file, and which provides a command?

| Question | Ubuntu | Rocky |
|---|---|---|
| Which **installed** package owns `/usr/sbin/sshd`? | `dpkg -S /usr/sbin/sshd` | `rpm -qf /usr/sbin/sshd` |
| Which package (installed or not) provides command `semanage`? | Type the command: Ubuntu's command-not-found helper suggests packages; or `apt-file search bin/semanage` after `sudo apt install apt-file && sudo apt-file update` | `dnf provides semanage` (or `dnf provides '*/semanage'`) |
| Which files does a package install? | `dpkg -L PKG` (installed); `apt-file list PKG` (not installed) | `rpm -ql PKG` (installed); `dnf repoquery -l PKG` |

**A merged-`/usr` trap:** on current systems `/bin`, `/sbin` and `/lib` are symbolic links into `/usr` (C02-L04). Packages record one of the two spellings. If `dpkg -S /bin/ls` says `no path found`, try `dpkg -S /usr/bin/ls` (or `dpkg -S "$(readlink -f /bin/ls)"`).

### 4.10 Holding, pinning and rolling back

**Hold** a package when you must not upgrade it yet: a database whose next version needs a migration, or `kubectl` that must match the cluster's version. A hold is a decision with an end date; write down why and when it will be lifted, because held packages also miss security fixes.

| Task | Ubuntu | Rocky |
|---|---|---|
| Hold at the installed version | `sudo apt-mark hold kubectl` | `sudo dnf install python3-dnf-plugin-versionlock` then `sudo dnf versionlock add kubectl` |
| List holds | `apt-mark showhold` | `dnf versionlock list` |
| Release | `sudo apt-mark unhold kubectl` | `sudo dnf versionlock delete kubectl` |
| Install an older version | `sudo apt install PKG=VERSION` (versions from `apt policy PKG`) | `sudo dnf downgrade PKG-VERSION` or `sudo dnf install PKG-VERSION` |
| Undo the last change | No built-in undo; read `/var/log/apt/history.log`, then install the old versions | `sudo dnf history undo last` (or a transaction ID) |

`apt` can also **pin** with priorities in `/etc/apt/preferences.d/` (for example, prefer a vendor's repository only for one package); that is beyond this lesson.

Rolling back works only if the old version is still available in a repository or cache. Ubuntu's archive keeps the release version (`noble`) and the newest update; Rocky keeps the packages published during the current minor release. Vendor repositories such as pkgs.k8s.io keep every patch version of a stream. For anything critical, keep the exact packages you deployed (C11 artifact repositories) or roll back by restoring a snapshot or image.

### 4.11 Automatic security updates

Unpatched software is one of the commonest ways servers are compromised. Both distributions can install security updates automatically:

**Ubuntu: unattended-upgrades** (installed by default on Ubuntu Server).

- `/etc/apt/apt.conf.d/20auto-upgrades` switches it on:
  ```text
  APT::Periodic::Update-Package-Lists "1";
  APT::Periodic::Unattended-Upgrade "1";
  ```
  (`"1"` means every day.) `sudo dpkg-reconfigure -plow unattended-upgrades` writes this file for you.
- `/etc/apt/apt.conf.d/50unattended-upgrades` decides **what** is installed; by default only the `-security` pocket (and Ubuntu Pro's ESM pockets if attached). Options include automatic reboot at a set time when a kernel update needs it (off by default).
- The systemd timers `apt-daily.timer` and `apt-daily-upgrade.timer` run it; logs are in `/var/log/unattended-upgrades/`.
- Test: `sudo unattended-upgrade --dry-run --debug`.

**Rocky: dnf-automatic.**

- `sudo dnf install dnf-automatic`, then in `/etc/dnf/automatic.conf`, section `[commands]`: `upgrade_type = security` and `apply_updates = yes` (the default only downloads).
- `sudo systemctl enable --now dnf-automatic.timer`.
- Security filtering relies on the advisory metadata (`updateinfo`) the repositories publish; check with `dnf updateinfo list --security`.

Automatic updates do not reboot by default, and a new kernel or C library is not used until the machine (or the service) restarts. Check `needrestart` (Ubuntu), `dnf needs-restarting -r` (Rocky, from `dnf-utils`/`dnf-plugins-core`) and plan reboots; C02-LAB25 returns to this.

### 4.12 Snap, Flatpak and tarballs in /opt

Not all software comes from the distribution's repositories:

- **Snap** (Canonical) packages bundle an application with its dependencies, update themselves automatically and run confined. Ubuntu uses snaps for some software (`lxd`, the Firefox desktop app). Commands: `snap list`, `snap info`, `sudo snap install NAME`, `snap refresh`. Snap packages come from the Snap Store.
- **Flatpak** does the same for desktop applications, mainly on Fedora and other desktops; rarely used on servers.
- **Tarballs**: some vendors ship a `.tar.gz` of prebuilt binaries. Convention: unpack into `/opt/NAME-VERSION/`, point a symlink `/opt/NAME` at the version in use (the release-switching pattern of C02-L05), and link the binary into `/usr/local/bin`. Verify the vendor's checksum or signature before unpacking, and remember that **nothing updates it for you**: you own its security patches.

Prefer, in order: the distribution's package, the vendor's signed repository, a snap (where it is the vendor's official channel), and a verified tarball last.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Package | Archive of files plus metadata (version, dependencies, scripts) | The program itself |
| Repository | Signed collection of packages with an index | A Git repository |
| Metadata / index | Description of every package in a repository, signed | The packages |
| Dependency resolution | Computing a consistent set of installs, upgrades and removals | Downloading |
| dpkg / rpm | Low-level tools: install one file, query the database | apt / dnf (high-level) |
| deb822 `.sources` | Block-format repository definition used by Ubuntu 24.04 | One-line `sources.list` entries |
| `Signed-By` / keyring | The key file trusted for one repository | The global keyring of `apt-key` |
| Pocket | Part of an Ubuntu release: `noble`, `-updates`, `-security`, `-backports` | Component (`main`, `universe`) |
| EPEL, CRB | Extra community packages for EL / developer libraries some of them need | Third-party vendor repositories |
| Hold / versionlock | Prevent a package from being upgraded | Removing it |
| Backport | Security fix applied to an older upstream version | Upgrading to the newest upstream |

## 5. Architecture and working principles

```mermaid
%% C02-D06 How apt and dnf resolve and fetch packages
flowchart TD
    CMD["Administrator<br/>sudo apt install nginx<br/>sudo dnf install nginx"]
    DEFS["1. Repository definitions<br/>Ubuntu: /etc/apt/sources.list.d/*.sources<br/>Rocky: /etc/yum.repos.d/*.repo"]
    META["2. Download metadata<br/>Ubuntu: InRelease + Packages lists (apt update)<br/>Rocky: repomd.xml + primary data (dnf makecache)"]
    KEYS["Repository keys<br/>Ubuntu: Signed-By keyring in /usr/share/keyrings or /etc/apt/keyrings<br/>Rocky: gpgkey= imported into the rpm database"]
    VERIFY{"3. Signature valid<br/>for this repository's key?"}
    RESOLVE["4. Resolve dependencies<br/>pick candidate versions (priorities, holds, versionlock)<br/>build a transaction: install / upgrade / remove"]
    SHOW["5. Show the plan and ask<br/>(-y answers yes)"]
    FETCH["6. Download packages<br/>.deb into /var/cache/apt/archives<br/>.rpm into /var/cache/dnf"]
    CHECK{"7. Checksums match the signed metadata?<br/>(dnf: package signature too, gpgcheck=1)"}
    LOW["8. Low-level tool unpacks and configures<br/>dpkg (Ubuntu) / rpm (Rocky)<br/>runs maintainer scripts, starts services if packaged so"]
    DB["9. Record<br/>/var/lib/dpkg/status, /var/log/apt/history.log<br/>rpm database, dnf history"]
    STOP["Stop with an error<br/>NO_PUBKEY / GPG check FAILED /<br/>Hash Sum mismatch"]
    CMD --> DEFS --> META
    KEYS -.-> VERIFY
    META --> VERIFY
    VERIFY -->|"no"| STOP
    VERIFY -->|"yes"| RESOLVE --> SHOW --> FETCH --> CHECK
    CHECK -->|"no"| STOP
    CHECK -->|"yes"| LOW --> DB
```

*Figure C02-D06: how apt and dnf turn "install nginx" into installed, recorded files, with the two points where signatures and checksums can stop the process.*

1. **Definitions.** The tool reads every repository definition: `.sources` and `.list` files for apt, `.repo` files for dnf. Disabled entries are skipped.
2. **Metadata.** apt downloads indexes only when you run `apt update`; dnf refreshes automatically when its cache expires. The metadata lists every package, version, dependency and checksum.
3. **Verify.** The metadata's signature is checked against the key the definition names. A missing key gives `NO_PUBKEY` (apt) or `GPG key ... is not installed` (dnf); a wrong signature stops the update for that repository only.
4. **Resolve.** For each requested package the tool picks a candidate version, honouring holds, versionlocks and priorities, and adds dependencies until the set is consistent, or reports that it cannot (`unmet dependencies`, `conflicting requests`).
5. **Show and confirm.** Read this list: an unexpected removal is your last chance to stop.
6. **Download** into a local cache.
7. **Check** every package against the checksum in the signed metadata (and, for rpm, its own signature). This is what makes a compromised mirror harmless: it cannot produce files matching signed checksums.
8. **Unpack and configure** with dpkg or rpm, running the package's scripts. On Ubuntu, packages that contain a service usually enable and start it; on Rocky they usually do not, and you `systemctl enable --now` it yourself.
9. **Record** the files and versions in the package database and the transaction in the history, which is what `dpkg -S`, `rpm -qf` and `dnf history undo` read later.

*Alt text: A flow from an administrator's install command through the package manager. It reads the repository definitions, downloads signed metadata and verifies it with the repository's key, resolves dependencies into a transaction, downloads and checks the packages, hands them to dpkg or rpm to unpack and run scripts, and records the result in the package database and history.*

## 6. Real-world engineering examples

**The Monday morning `NO_PUBKEY`.** A team's CI image build started failing with `The following signatures couldn't be verified because the public key is not available: NO_PUBKEY ...` for a vendor repository. The vendor had rotated its signing key; the build still downloaded the key from an old URL into the global keyring with `apt-key`. The fix was to fetch the new key from the vendor's current documentation into `/etc/apt/keyrings/vendor.gpg`, reference it with `Signed-By` in a `.sources` file, and add a monthly job that runs `apt update` on a test image so the next rotation is noticed on a weekday, not during a release.

**A frozen repository nobody noticed.** In early 2024 a platform team's node bootstrap scripts still pointed at `apt.kubernetes.io`. New nodes failed to install `kubelet` the day the old repository was removed (DEP-45). The repository definition lived in four different scripts. They moved it into one configuration-management role, switched to `pkgs.k8s.io` with a per-minor-version stream, and added a version hold so that nodes would not change minor versions during an upgrade.

**Rolling back a bad update.** After an automatic update of a monitoring agent on a RHEL-family fleet, the agent stopped reporting on a few servers. `dnf history` showed the exact transaction and version change. `dnf history undo` on one canary server restored the previous version and the agent recovered; the team then applied a `versionlock` to the old version fleet-wide while the vendor fixed the bug, and recorded an expiry date for the lock in their ticket.

## 7. Technical demonstration

Run 7.1-7.2 on **ubu1** and 7.3-7.4 on **rocky1**; 7.5 covers both. Versions, sizes, dates and transaction IDs will differ; `N` in a version string stands for whatever is current on your mirror.

### 7.1 Everyday apt and dpkg (Ubuntu 24.04)

```bash
sudo apt update
apt policy nginx
sudo apt install -y nginx
dpkg -l nginx | tail -n 1
dpkg -L nginx-common | grep -m 3 etc/nginx
dpkg -S /usr/sbin/sshd
systemctl is-active nginx
```

```text
Hit:1 http://archive.ubuntu.com/ubuntu noble InRelease
Get:2 http://archive.ubuntu.com/ubuntu noble-updates InRelease [126 kB]
...
Reading package lists... Done
Building dependency tree... Done
N packages can be upgraded. Run 'apt list --upgradable' to see them.
nginx:
  Installed: (none)
  Candidate: 1.24.0-2ubuntu7.N
  Version table:
     1.24.0-2ubuntu7.N 500
        500 http://archive.ubuntu.com/ubuntu noble-updates/main amd64 Packages
        500 http://security.ubuntu.com/ubuntu noble-security/main amd64 Packages
     1.24.0-2ubuntu7 500
        500 http://archive.ubuntu.com/ubuntu noble/main amd64 Packages
...
ii  nginx   1.24.0-2ubuntu7.N amd64  small, powerful, scalable web/proxy server
/etc/nginx
/etc/nginx/conf.d
/etc/nginx/fastcgi.conf
openssh-server: /usr/sbin/sshd
active
```

- `Hit` means the index had not changed; `Get` means it was downloaded. Any `Err` or `W:` line deserves reading, especially for third-party repositories.
- `apt policy` shows the candidate (highest priority, then highest version) and where each version comes from. `500` is the default priority. The release version (`noble`) is still listed, which is what makes `apt install nginx=1.24.0-2ubuntu7` a possible rollback. Exact version strings change with updates.
- The configuration files belong to `nginx-common`, a dependency, which is why `dpkg -L nginx` alone shows little.
- Ubuntu started nginx during installation (`active`). Check with `ss -ltn` that port 80 listens, and remove it when you no longer need it: `sudo apt purge -y nginx nginx-common && sudo apt autoremove -y`.

### 7.2 A signed vendor repository in deb822 format (Ubuntu 24.04)

```bash
K8S=v1.36
sudo install -d -m 0755 /etc/apt/keyrings
curl -fsSL "https://pkgs.k8s.io/core:/stable:/$K8S/deb/Release.key" \
  | sudo gpg --dearmor --yes -o "/etc/apt/keyrings/kubernetes-$K8S.gpg"
sudo chmod 644 "/etc/apt/keyrings/kubernetes-$K8S.gpg"
sudo tee /etc/apt/sources.list.d/kubernetes.sources >/dev/null <<EOF
Types: deb
URIs: https://pkgs.k8s.io/core:/stable:/$K8S/deb/
Suites: /
Signed-By: /etc/apt/keyrings/kubernetes-$K8S.gpg
EOF
sudo apt update 2>&1 | grep pkgs.k8s.io
sudo apt install -y kubectl
kubectl version --client
sudo apt-mark hold kubectl && apt-mark showhold
```

```text
Get:5 https://pkgs.k8s.io/core:/stable:/v1.36/deb  InRelease [... B]
Get:6 https://pkgs.k8s.io/core:/stable:/v1.36/deb  Packages [...]
...
Client Version: v1.36.N
Kustomize Version: v5...
kubectl set on hold.
kubectl
```

- `curl -fsSL`: fail on HTTP errors (`-f`), silent but show errors (`-sS`), follow redirects (`-L`). Piping to `gpg --dearmor` converts the ASCII key to the binary keyring format; `--yes` overwrites an older copy.
- This repository is a **flat** repository: `Suites: /` names an exact path, so the `Components` field must be left out.
- `Signed-By` means this key is trusted for this repository only. No `apt-key`, nothing in `trusted.gpg.d`.
- The hold stops `apt upgrade` from moving `kubectl`; `apt upgrade` will now list it as "kept back" or "held".

**Common errors:** `NO_PUBKEY` (the `Signed-By` path is wrong or the file is not readable: `ls -l /etc/apt/keyrings`); `Malformed entry` (a typo in a field name or a missing blank line between blocks); `does not have a Release file` (wrong URI, often an old minor version that no longer exists).

### 7.3 Everyday dnf and rpm (Rocky 9)

```bash
dnf repolist
sudo dnf install -y nginx
rpm -q nginx
systemctl is-active nginx; systemctl is-enabled nginx
rpm -qf /usr/sbin/sshd
dnf provides semanage
dnf history | head -n 4
```

```text
repo id                     repo name
appstream                   Rocky Linux 9 - AppStream
baseos                      Rocky Linux 9 - BaseOS
extras                      Rocky Linux 9 - Extras
...
nginx-1.20.1-N.el9.x86_64
inactive
disabled
openssh-server-8.7p1-N.el9.x86_64
policycoreutils-python-utils-3.N-N.el9.noarch : SELinux policy core python utilities
Repo        : appstream
Matched from:
Filename    : /usr/sbin/semanage
ID     | Command line             | Date and time    | Action(s)      | Altered
--------------------------------------------------------------------------------
     4 | install -y nginx         | 2026-11-12 11:04 | Install        |    3
...
```

- Unlike Ubuntu, Rocky does not start or enable a service when its package is installed: `sudo systemctl enable --now nginx` if you want it running.
- `dnf provides` searches all enabled repositories, so it also answers "which package would give me this command?". The version numbers shown are examples.
- `dnf history` numbers each transaction; `Altered` counts packages changed (nginx plus its dependencies). Clean up later with `sudo dnf remove -y nginx`.

### 7.4 Vendor repository, upgrade, undo and versionlock (Rocky 9)

```bash
K8S=v1.36
sudo tee /etc/yum.repos.d/kubernetes.repo >/dev/null <<EOF
[kubernetes]
name=Kubernetes $K8S
baseurl=https://pkgs.k8s.io/core:/stable:/$K8S/rpm/
enabled=1
gpgcheck=1
gpgkey=https://pkgs.k8s.io/core:/stable:/$K8S/rpm/repodata/repomd.xml.key
EOF
dnf list --showduplicates kubectl | tail -n 3
sudo dnf install -y kubectl-1.36.0
sudo dnf upgrade -y kubectl
rpm -q kubectl
sudo dnf history undo last -y
rpm -q kubectl
sudo dnf install -y python3-dnf-plugin-versionlock
sudo dnf versionlock add kubectl
dnf versionlock list
```

```text
Importing GPG key 0x........:
 Userid     : "isv:kubernetes OBS Project <isv:kubernetes@build.opensuse.org>"
 Fingerprint: ....
kubectl.x86_64        1.36.0-150500.1.1       kubernetes
kubectl.x86_64        1.36.N-150500.1.1       kubernetes
...
kubectl-1.36.N-150500.1.1.x86_64
...
kubectl-1.36.0-150500.1.1.x86_64
Adding versionlock on: kubectl-0:1.36.0-150500.1.1.*
kubectl-0:1.36.0-150500.1.1.*
```

- The first use of the repository imports its key after showing the fingerprint; compare it with the Kubernetes documentation if this is a production system. The key's user ID shown is the one the project used when this lesson was written and may change.
- `dnf history undo last` reversed the upgrade transaction, which dnf records as a **downgrade**. It works because the repository still has 1.36.0.
- The versionlock pins the exact version-release; `dnf upgrade` will now skip kubectl and say so.

**Common errors:** `GPG check FAILED` (wrong `gpgkey` URL or a changed key); `No match for argument: kubectl-1.36.0` (the stream in `baseurl` does not contain that version); `Cannot find a valid baseurl` (no network or a typo in the URL).

### 7.5 Automatic security updates (Ubuntu 24.04, then Rocky 9)

**Ubuntu (ubu1):**

```bash
cat /etc/apt/apt.conf.d/20auto-upgrades
grep -A3 'Allowed-Origins' /etc/apt/apt.conf.d/50unattended-upgrades | head -n 5
systemctl list-timers 'apt-daily*' --no-pager
sudo unattended-upgrade --dry-run 2>&1 | tail -n 2
```

```text
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
Unattended-Upgrade::Allowed-Origins {
        "${distro_id}:${distro_codename}";
        "${distro_id}:${distro_codename}-security";
...
NEXT                         LEFT  LAST  PASSED  UNIT                    ACTIVATES
Thu 2026-11-12 18:21:04 UTC  6h    ...   ...     apt-daily.timer         apt-daily.service
Fri 2026-11-13 06:40:31 UTC  19h   ...   ...     apt-daily-upgrade.timer apt-daily-upgrade.service
...
```

If `20auto-upgrades` is missing or has `"0"`, run `sudo dpkg-reconfigure -plow unattended-upgrades` and answer Yes. The first `Allowed-Origins` line (`${distro_codename}` without a suffix) refers to the release pocket, which never changes after release, so in practice only `-security` (and ESM, when attached) updates are installed. Timer times are randomised per machine.

**Rocky (rocky1):**

```bash
sudo dnf install -y dnf-automatic
sudo sed -i -e 's/^upgrade_type *=.*/upgrade_type = security/' \
            -e 's/^apply_updates *=.*/apply_updates = yes/' /etc/dnf/automatic.conf
grep -E '^(upgrade_type|apply_updates)' /etc/dnf/automatic.conf
sudo systemctl enable --now dnf-automatic.timer
systemctl list-timers dnf-automatic.timer --no-pager
dnf updateinfo list --security | head -n 3
```

```text
upgrade_type = security
apply_updates = yes
NEXT                         LEFT  LAST PASSED UNIT                ACTIVATES
Fri 2026-11-13 06:23:11 UTC  19h   -    -      dnf-automatic.timer dnf-automatic.service
...
```

`dnf updateinfo` prints nothing when the machine is fully patched. Note that a versionlocked package is also excluded from automatic updates; that is the price of a hold.

## 8. Hands-on lab

The full lab is in [`../labs/LAB09_Install_Audit_And_Roll_Back_Software/README.md`](../labs/LAB09_Install_Audit_And_Roll_Back_Software/README.md). Summary:

- **Objective:** on both VMs install NGINX from the distribution, add the Kubernetes v1.36 repository with a signed key in the current format, install `kubectl`, find which package owns `/usr/sbin/sshd`, pin a package, enable automatic security updates, and on rocky1 upgrade `kubectl` and undo it with `dnf history`.
- **Environment and cost:** ubu1 and rocky1 with internet access; free; about 50 minutes; needs `sudo`.
- **Validation:** `sudo bash check.sh` on each VM verifies the repository definition and key (no `apt-key`), the installed packages, your answer file, the hold or versionlock, the automatic-update configuration and, on rocky1, the rolled-back version and the downgrade in `dnf history`.
- **Cleanup:** `sudo bash cleanup.sh` removes what the lab added and restores the automatic-update settings it found.

**Browser practice:** this lesson's page offers an in-browser Linux terminal with a preloaded offline repository (Alpine's `apk`) to practise install, query, owner-of-file and remove. apt and dnf themselves stay in the local lab.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `E: Unable to locate package X` | Index not refreshed, wrong name, or the component (`universe`) or repository is not enabled | `sudo apt update`; `apt search X`; check `ubuntu.sources` Components |
| `NO_PUBKEY ABCD...` | Key missing, unreadable, or not the one named in `Signed-By` | Re-download into `/etc/apt/keyrings/`, `chmod 644`, check the path in the `.sources` file |
| `Key is stored in legacy trusted.gpg keyring` warning | A key added with `apt-key` | Move it to `/etc/apt/keyrings/NAME.gpg` and reference it with `Signed-By`; remove it from the legacy keyring |
| `Could not get lock /var/lib/dpkg/lock-frontend` | Another apt run, often unattended-upgrades right after boot | Wait (`ps aux \| grep -E 'apt\|dpkg'`); never delete the lock files |
| `dpkg was interrupted, you must manually run 'sudo dpkg --configure -a'` | A previous run was killed half-way | Run exactly that, then `sudo apt -f install` |
| `The following packages have been kept back` | A held package, phased update, or an upgrade that needs new packages | `apt-mark showhold`; wait for phasing; `sudo apt install PKG` to accept new dependencies |
| `404 Not Found` / `does not have a Release file` for a vendor repository | The repository moved or that version stream was removed (pkgs.k8s.io, DEP-45) | Read the vendor's current instructions; update the definition |
| `GPG check FAILED` / `public key ... is not installed` (dnf) | Missing or wrong `gpgkey`, or key rotated | Fix the `.repo` file; `sudo rpm --import KEYURL` if documented |
| `Error: Unable to find a match` (dnf) | Package in a repository that is disabled (EPEL, CRB) | `dnf repolist --all`; enable it |
| `nothing provides libX needed by Y` (dnf) | An EPEL package needs CRB | `sudo dnf config-manager --set-enabled crb` |
| A held package never gets security fixes | That is what a hold does | Review holds monthly; lift them as soon as possible |
| Rollback fails: version not available | The repository kept only newer versions | Use a cached package, a snapshot or an image; keep deployed packages in an artifact store |

**Debugging procedure:** read the **first** error line, not the last; identify which repository or package it names; check the definition file (`cat` the `.sources`/`.repo`), the key (`ls -l /etc/apt/keyrings`, `rpm -qa gpg-pubkey*`) and network reachability (`curl -I URL`); then rerun with the single failing repository fixed.

**Security mistakes to avoid:** `apt-key add` or keys in `trusted.gpg.d` for third-party repositories; `[trusted=yes]` or `gpgcheck=0` "to make it work"; `curl URL | sudo bash` installers you have not read; installing `.deb`/`.rpm` files downloaded from unknown websites; leaving holds without an owner and end date; disabling automatic security updates because "they might break something" instead of testing them.

## 10. Best practices

- **Prefer the distribution's packages**, then the vendor's signed repository, then snaps, then verified tarballs (section 4.12).
- **One key per repository** with `Signed-By`, keys in `/etc/apt/keyrings/`, definitions in deb822 `.sources` files. On Rocky, `gpgcheck=1` always.
- **Record the source and date** of every third-party repository definition, and keep the definitions in version control or configuration management (C14).
- **Use `apt-get`/`apt-cache` and `-y` in scripts**, with `DEBIAN_FRONTEND=noninteractive`; use `apt` interactively.
- **Read the transaction** before confirming, especially removals and kernel changes.
- **Enable automatic security updates** on every server and plan reboots for kernel and library updates; monitor the logs (`/var/log/unattended-upgrades/`, `journalctl -u dnf-automatic`).
- **Holds are temporary** and documented with a reason, an owner and an end date.
- **Audit regularly:** `apt list --upgradable` / `dnf check-update`, `apt-mark showhold` / `dnf versionlock list`, the list of third-party repositories, and installed packages from outside any repository (`apt list --installed | grep local` or `dnf list extras`).

## 11. Knowledge check

1. **(Multiple choice)** On Ubuntu 24.04, where are the distribution's own repositories defined by default?
   a) `/etc/apt/sources.list` b) `/etc/apt/sources.list.d/ubuntu.sources` c) `/etc/yum.repos.d/ubuntu.repo` d) `/var/lib/apt/lists/`
2. **(Conceptual)** Explain why `apt-key add` was deprecated, and describe the two parts of the replacement.
3. **(Practical)** Give the command on each distribution that answers "which installed package owns `/usr/bin/curl`?" and the command on Rocky that answers "which package would give me the `semanage` command?".
4. **(Conceptual)** What is the difference between `apt upgrade` and `apt full-upgrade`, and between `apt remove` and `apt purge`?
5. **(Scenario)** A server's `apt update` prints `E: The repository 'https://apt.kubernetes.io kubernetes-xenial Release' does not have a Release file.` What happened, and what do you change?
6. **(Practical)** Yesterday's `dnf upgrade` on rocky1 broke a tool. Write the commands to find the transaction, undo it, and stop the package from upgrading again until the vendor fixes it.
7. **(Output interpretation)** `apt policy nginx` shows `Installed: 1.24.0-2ubuntu7.N`, `Candidate: 1.24.0-2ubuntu7.N`, and the release version `1.24.0-2ubuntu7` with priority 500 from `noble/main`. Upstream nginx.org lists much newer versions. Is the server missing security fixes? Explain.
8. **(Scenario)** You must keep `kubectl` at the cluster's minor version on both VMs. What do you do on each distribution, and what risk does it create?
9. **(Practical)** Which file and which two settings turn on automatic security updates on Ubuntu, and which settings and unit do the same on Rocky?
10. **(Conceptual)** Rocky does not start nginx after `dnf install nginx`, Ubuntu does after `apt install nginx`. Why does this matter for an automation script that installs a web server on both?

Answers with explanations: [`../exercises/L09_answers.md`](../exercises/L09_answers.md)

## 12. Practical assignment

**Write a software inventory and patch report for ubu1 and rocky1.** The Brewbase auditor wants a one-page report for each server.

Produce `inventory-ubu1.md` and `inventory-rocky1.md`, each containing:

1. OS release and kernel (`/etc/os-release`, `uname -r`).
2. Number of installed packages, and the command you used.
3. Every repository that is enabled: name, URL, and how it is signed (keyring file and `Signed-By`, or `gpgkey` and `gpgcheck`). Flag anything using `apt-key`/`trusted.gpg.d`, `trusted=yes` or `gpgcheck=0`.
4. Every package installed **not** from the distribution (vendor repositories, local files), with its version and origin.
5. Packages with pending updates, and separately pending **security** updates (`apt list --upgradable` with the `-security` origin; `dnf updateinfo list --security`).
6. Holds or versionlocks, each with a reason and an end date you propose.
7. The automatic-update configuration and when it last ran (timer status or logs).
8. Three recommendations, ranked by risk.

**Acceptance criteria:**

- Every fact in the report is backed by a command shown next to it, and the commands are correct for that distribution.
- Section 3 covers all enabled repositories, including the distribution's own.
- Section 5 distinguishes security updates from other updates.
- The recommendations follow from the evidence (for example "remove legacy key X", "lift hold on Y after date Z", "reboot to load kernel N").

Hints (open only after a real attempt): [`../exercises/L09_hints.md`](../exercises/L09_hints.md) · Reference solution (open last): [`../exercises/L09_solution.md`](../exercises/L09_solution.md)

## 13. Lesson summary

- A package manager installs **signed** packages from **repositories**, resolves **dependencies**, records every file and keeps a history: `apt`+`dpkg` on Ubuntu, `dnf`+`rpm` on Rocky.
- apt needs `apt update` before acting; dnf refreshes itself. `upgrade` vs `full-upgrade`, `remove` vs `purge`, `autoremove`; `dnf history` and `undo`.
- Ubuntu 24.04 defines repositories in deb822 **`.sources`** files; third-party keys go in **`/etc/apt/keyrings/`** and are bound to one repository with **`Signed-By`**. `apt-key` is deprecated and gone in newer releases.
- Rocky uses `.repo` files with `gpgcheck=1` and `gpgkey`; BaseOS, AppStream, extras, plus CRB and EPEL when needed (`dnf config-manager`).
- Vendor repositories move (`apt.kubernetes.io` → `pkgs.k8s.io`, DEP-45): keep definitions in version control and review them.
- `dpkg -S` / `rpm -qf` find a file's owner; `dnf provides` and Ubuntu's command-not-found (or `apt-file`) find the package for a missing command.
- **Hold** with `apt-mark hold` / `dnf versionlock`, **roll back** with `apt install PKG=VER` / `dnf history undo`, and turn on **unattended-upgrades** / **dnf-automatic** for security updates.

## 14. Further learning

Optional. This lesson is complete without these.

- [Ubuntu Server documentation](https://ubuntu.com/server/docs/) (Canonical): the package management and "automatic updates" pages describe apt, deb822 sources and unattended-upgrades on Ubuntu Server.
- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): "Managing software with the DNF tool" and "Managing and monitoring security updates" for RHEL 9 apply to Rocky Linux 9.
- [The Debian Administrator's Handbook](https://debian-handbook.info/) (Raphaël Hertzog and Roland Mas): the APT and dpkg chapters explain the Debian packaging system in depth.
