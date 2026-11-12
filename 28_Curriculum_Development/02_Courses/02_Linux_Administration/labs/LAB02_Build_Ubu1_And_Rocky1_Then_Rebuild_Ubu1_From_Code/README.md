# C02-LAB02 Build ubu1 and rocky1, then rebuild ubu1 from code

> Lesson: [C02-L02 Build a reproducible Linux lab](../../lessons/L02_Build_A_Reproducible_Linux_Lab_Ubuntu_Server_And_Rocky_Linux.md) · Tier: `local-vm` · Cost: free · About 2.5 hours · Status: draft

## Objective

Install the two servers every later C02 lab uses, **ubu1** (Ubuntu Server 24.04 LTS) and **rocky1** (Rocky Linux 9), each with a NAT adapter and a host-only adapter. Prove they reach the internet and each other, snapshot both, then **delete ubu1 and recreate it unattended** from a cloud-init autoinstall file with the same user and packages. A check script run on each VM reports OS version, network reachability, the expected user and the expected packages.

## Environment and cost

Your own computer with VirtualBox 7.x, Hyper-V or UTM (C01-L05), 8 GB RAM minimum and 40 GB free disk. Free. Downloads: about 3 GB (Ubuntu Server ISO) and about 2 GB (Rocky minimal ISO), plus updates. Nothing is exposed outside your computer: the host-only network is private and NAT accepts no incoming connections.

**Low-spec or Multipass users:** do Parts A5, D and F with Multipass (lesson section 4.9) and use a second Multipass Ubuntu instance named `rocky1`-in-spirit, for example `ubu-peer`; set `C02_UBU1_IP` and `C02_ROCKY1_IP` to the addresses `multipass list` shows when you run `check.sh`. You will miss the Rocky steps; come back to Part C when you can.

## Prerequisites

- C02-L01 and C02-L02 sections 4.1-4.8 read.
- A working hypervisor and the C01-L05 skills: create a VM, attach an ISO, verify a checksum.
- Your course repository copy on the host (the folder that contains `28_Curriculum_Development`).

## Tools and versions

| Where | Tool | Written against |
|---|---|---|
| Host | VirtualBox / Hyper-V / UTM | VirtualBox 7.2 on Windows 11 (Hyper-V and UTM steps given where they differ) |
| Host | OpenSSH client (`ssh`, `scp`, `ssh-keygen`) | Built into Windows 11, macOS and Linux |
| ubu1 | Ubuntu Server 24.04.5 LTS, Subiquity installer, cloud-init, `cloud-localds` (cloud-image-utils) | `ubuntu-24.04.5-live-server-amd64.iso` |
| rocky1 | Rocky Linux 9.8, Anaconda installer, Minimal Install | `Rocky-9.8-x86_64-minimal.iso` |
| Both | Bash, iproute2 (`ip`), `ping`, `systemctl`, `apt` / `dnf` | Installed by default |

Newer 24.04.x or 9.x point releases work the same way; record the ones you used in the inventory.

## What you will build (sketch)

```text
Host 192.168.56.1 (host-only)            Internet
   │  ssh / scp                              ▲
   ├──────────────┬───────────────           │ NAT (one per VM)
   │              │                          │
 ubu1 enp0s8 192.168.56.11      ubu1 enp0s3 10.0.2.15 ──┘
 rocky1 enp0s8 192.168.56.12    rocky1 enp0s3 10.0.2.15 ─┘
Host files: lab-inventory.md, ubu1-autoinstall.yaml, ubu1-user-data.yaml, seed.iso, ~/.ssh/c02_lab(.pub)
```

## Steps

### Part A: prepare the host (about 20 minutes plus downloads)

**A1. Download the ISOs** into your Downloads folder:

| Host CPU | Ubuntu Server | Rocky Linux 9 |
|---|---|---|
| x86-64 | `ubuntu-24.04.5-live-server-amd64.iso` from `https://releases.ubuntu.com/24.04/` | `Rocky-9.8-x86_64-minimal.iso` from `https://download.rockylinux.org/pub/rocky/9/isos/x86_64/` |
| Apple Silicon | the newest `ubuntu-24.04.x-live-server-arm64.iso` from `https://cdimage.ubuntu.com/releases/24.04/release/` | the `aarch64` minimal ISO from `https://download.rockylinux.org/pub/rocky/9/isos/aarch64/` |

Take the newest 24.04.x and 9.x files in those folders. Do not use the big "Download" button on ubuntu.com, which offers 26.04.

**A2. Verify both checksums** (C01-L05 section 7.3). Ubuntu publishes `SHA256SUMS` in the same folder; Rocky publishes `CHECKSUM` (lines look like `SHA256 (Rocky-9.8-x86_64-minimal.iso) = 1a2b...`).

```powershell
# Windows PowerShell, in Downloads
(Get-FileHash .\ubuntu-24.04.5-live-server-amd64.iso -Algorithm SHA256).Hash -eq "<paste the hash from SHA256SUMS>"
(Get-FileHash .\Rocky-9.8-x86_64-minimal.iso -Algorithm SHA256).Hash -eq "<paste the hash from CHECKSUM>"
```

```text
True
True
```

On macOS or Linux: `shasum -a 256 <file>` or `sha256sum <file>` and compare by eye. `False` means a damaged download: delete it and download again.

**A3. Create the host-only network.**
- **VirtualBox:** *File → Tools → Network Manager → Host-only Networks*. Use the existing adapter if it shows `192.168.56.1/255.255.255.0`; otherwise **Create** one and set that address. Leave its DHCP server as it is (it hands out .101-.254, away from our .11 and .12).
- **Hyper-V:** run the two `New-VMSwitch` / `New-NetIPAddress` commands in lesson section 7.2 as Administrator.
- **UTM:** nothing to create; you add a *Host Only* network device to each VM and read its subnet later (lesson section 4.2).

**A4. Start your inventory.** Copy this lab's `files/lab-inventory.md` to a folder on your host, for example `Documents\c02-lab\lab-inventory.md`, and fill in the *Host* table now: host OS, RAM, hypervisor version, host-only network name and address.

**A5. Make an SSH key pair for the lab** (on the host):

```powershell
# Windows PowerShell, macOS or Linux terminal
ssh-keygen -t ed25519 -f $HOME/.ssh/c02_lab -C c02-lab
```

```text
Generating public/private ed25519 key pair.
Enter passphrase (empty for no passphrase):
Enter same passphrase again:
Your identification has been saved in C:\Users\you/.ssh/c02_lab
Your public key has been saved in C:\Users\you/.ssh/c02_lab.pub
```

Choose a passphrase and record *where* you keep it (inventory, credentials table). `c02_lab` is the private key and never leaves the host; `c02_lab.pub` is the public key you will put on ubu1. (Keys are explained in C02-L19.)

### Part B: install ubu1 (about 30 minutes)

**B1. Create the VM** named `ubu1`: Linux / Ubuntu (64-bit or ARM64), 2 vCPUs, 2048 MB RAM, a **25 GB** dynamically allocated disk, **adapter 1 NAT**, **adapter 2 host-only** (the network from A3), the Ubuntu Server ISO in the virtual DVD drive. VirtualBox users can paste lesson section 7.1's commands instead; Hyper-V users section 7.2's. In the VirtualBox wizard, tick **Skip Unattended Installation**: VirtualBox's own unattended mode would answer the installer for you, and in this part you want to see every screen.

**B2. Install**, following lesson section 4.3 screen by screen. The three choices that matter most:
- **Network configuration:** the second interface (host-only) → *Edit IPv4* → *Manual*: subnet `192.168.56.0/24`, address `192.168.56.11`, gateway and name servers **empty**.
- **Storage:** *Use an entire disk*, *Set up this disk as an LVM group* ticked.
- **Profile:** server name `ubu1`, username `learner`. **SSH:** *Install OpenSSH server* ticked.

**B3. Reboot and log in** on the console as `learner`.

**B4. Check the network from the console:**

```bash
# ubu1
ip -br address
ping -c 2 192.168.56.1
ping -c 2 ubuntu.com
```

Expected: `enp0s3` (or `eth0`) with a DHCP address, `enp0s8` (or `eth1`) with `192.168.56.11/24`, and replies from both pings (lesson section 7.3 shows the full output). If the host-only interface has no address, see Troubleshooting.

**B5. Log in over SSH from the host** and stay there for the rest of the lab: `ssh learner@192.168.56.11`, answer `yes` to the fingerprint question, enter your password.

### Part C: install rocky1 (about 30 minutes)

With 8 GB of host RAM you can leave ubu1 running for this part; shut it down if the host becomes slow.

**C1. Create the VM** named `rocky1` with the same sizes and adapters as ubu1 and the Rocky minimal ISO (VirtualBox type *Linux / Red Hat (64-bit)*, ostype `RedHat_64`). Tick **Skip Unattended Installation** in VirtualBox.

**C2. Install**, following lesson section 4.4. The settings that matter most:
- **Software Selection:** Minimal Install. **KDUMP:** disabled.
- **Network & Host Name:** host name `rocky1` (**Apply**); both adapters **ON**; second adapter → Configure → *General*: *Connect automatically with priority*; *IPv4 Settings*: Manual, `192.168.56.12` / `24`, no gateway. Check that the first adapter also connects automatically.
- **Root Password:** *Lock root account* ticked. **User Creation:** `learner`, administrator (wheel) ticked.

**C3. Reboot, log in on the console, check the network:**

```bash
# rocky1
ip -br address
ping -c 2 192.168.56.11
ping -c 2 rockylinux.org
```

Expected: the host-only adapter shows `192.168.56.12/24`, ubu1 and the internet both answer.

**C4. Log in over SSH from the host:** `ssh learner@192.168.56.12`.

### Part D: updates, baseline and the first check (both servers, about 20 minutes)

**D1. Copy the course labs to both servers.** On the **host**, from the folder that contains `28_Curriculum_Development`:

```powershell
scp -r 28_Curriculum_Development/02_Courses/02_Linux_Administration/labs learner@192.168.56.11:c02-labs
scp -r 28_Curriculum_Development/02_Courses/02_Linux_Administration/labs learner@192.168.56.12:c02-labs
scp $HOME/.ssh/c02_lab.pub learner@192.168.56.11:c02_lab.pub
```

Every later lab assumes the labs are in `~/c02-labs` on each server. (Alternatively, install Git and clone your copy of the course repository; Git is preinstalled on Ubuntu Server, `sudo dnf install git` on Rocky.)

**D2. Update and install the baseline** (lesson section 4.5):

```bash
# ubu1
sudo apt update && sudo apt upgrade -y
sudo apt install -y tree bash-completion vim jq tldr
[ -f /var/run/reboot-required ] && sudo reboot
```

```bash
# rocky1
sudo dnf upgrade -y
sudo dnf install -y tree bash-completion vim-enhanced jq man-pages
sudo dnf needs-restarting -r || sudo reboot
```

The first `dnf` command on rocky1 may ask you to import the Rocky Linux signing key; answer `y`. `needs-restarting -r` exits with status 1 when a reboot is needed, so `|| sudo reboot` reboots only then. (If your system says `No such command: needs-restarting`, install `dnf-utils` or simply reboot after any kernel update.)

**D3. Run the lab setup and check on each server:**

```bash
# ubu1 and rocky1
cd ~/c02-labs/LAB02_Build_Ubu1_And_Rocky1_Then_Rebuild_Ubu1_From_Code
bash setup.sh
bash check.sh
```

`check.sh` asks for your password (it re-runs itself with `sudo` to read the root account's status). Expected on rocky1 (ubu1 is similar, and also checks its files in `~/c02-lab02`, which fail until Part F):

```text
OS: Rocky Linux 9.8 (Blue Onyx)
copied /home/learner/c02-lab02/ubu1-autoinstall.yaml
...
Lab ready in /home/learner/c02-lab02. Next: follow Part D of the README, then run: bash check.sh
[sudo] password for learner:
PASS OS is Rocky Linux 9.8 (Blue Onyx)
INFO kernel 5.14.0-687.5.1.el9_8.x86_64
PASS hostname is rocky1
PASS host-only address 192.168.56.12/24 is configured
PASS default route via the NAT network exists
PASS DNS resolution works (internet through NAT)
PASS ubu1 (192.168.56.11) answers ping over the host-only network
PASS user learner exists (uid 1000)
PASS learner is in the wheel group
PASS root account is locked
PASS OpenSSH server is active (sshd.service)
PASS package tree installed
PASS package bash-completion installed
PASS package vim-enhanced installed
PASS package jq installed
PASS package man-pages installed
RESULT: all checks passed
```

Fix every `FAIL` before continuing; the message says what to do.

### Part E: snapshots and the inventory (about 10 minutes)

**E1.** Shut both servers down (`sudo poweroff`) and take a snapshot of each named **`01-base-installed`** (VirtualBox: *Machine → Take Snapshot*, or `vbm snapshot ubu1 take 01-base-installed`; Hyper-V: `Checkpoint-VM`; UTM: the snapshot is the VM's *Clone* or the disk's backup, as in C01-L06).

**E2.** Complete the *Servers* table of your inventory for both: ISO and checksum result, `PRETTY_NAME`, `uname -r`, interface names and addresses, admin user and group, the baseline packages and the snapshot name and date. Fill the *Credentials handling* table: where the `learner` password and the SSH key passphrase are kept.

### Part F: destroy ubu1 and rebuild it from code (about 40 minutes)

**F1. Fill in and validate the autoinstall file on ubu1** exactly as lesson section 7.4 shows: password hash, public key (`~/c02_lab.pub`), interface names from `ip -br link`, then `cloud-init schema` for both YAML files. Open the result and read every line: `less ~/c02-lab02/ubu1-autoinstall.yaml` (press `q` to quit). If your keyboard is not a US layout, change `layout: us` with `nano ~/c02-lab02/ubu1-autoinstall.yaml` (Ctrl+O, Enter saves; Ctrl+X exits).

**F2. Build the seed and check it:**

```bash
# ubu1
cd ~/c02-lab02
sudo apt install -y cloud-image-utils
cloud-localds seed.iso ubu1-autoinstall.yaml meta-data
file seed.iso
bash ~/c02-labs/LAB02_Build_Ubu1_And_Rocky1_Then_Rebuild_Ubu1_From_Code/check.sh
```

```text
seed.iso: ISO 9660 CD-ROM filesystem data 'cidata'
...
PASS ubu1-autoinstall.yaml has no placeholders left
PASS ubu1-autoinstall.yaml passes cloud-init schema
PASS ubu1-user-data.yaml has no placeholders left
PASS ubu1-user-data.yaml passes cloud-init schema
PASS seed.iso is an ISO 9660 image labelled cidata
RESULT: all checks passed
```

**F3. Copy the code to the host** (run on the host, in your `c02-lab` folder): `scp learner@192.168.56.11:c02-lab02/seed.iso .` and the same for `ubu1-autoinstall.yaml` and `ubu1-user-data.yaml`. Open the YAML files on the host to confirm they arrived. **Do not continue until they are on the host**: after F4 they exist nowhere else.

**F4. Destroy ubu1.** Power it off and delete the VM *and its disk files* (VirtualBox: right-click → *Remove* → *Delete all files*, or `vbm unregistervm ubu1 --delete`; Hyper-V: `Remove-VM ubu1` and delete its `.vhdx`). Its snapshots go with it. Write the deletion in the inventory's change log.

**F5. Create a new, empty ubu1** with the settings recorded in your inventory (2 vCPU, 2048 MB, 25 GB, NAT + host-only) and **two** virtual DVD drives: the Ubuntu Server ISO and `seed.iso`. In VirtualBox: attach the Server ISO on SATA port 1, then *Settings → Storage → Controller: SATA → Add optical drive* and choose `seed.iso` (or `vbm storageattach ubu1 --storagectl SATA --port 2 --device 0 --type dvddrive --medium seed.iso`). Hyper-V: `Add-VMDvdDrive -VMName ubu1 -Path <full path to seed.iso>` after the first DVD drive. Skip VirtualBox's unattended installation as before.

**F6. Boot and confirm.** Choose *Try or Install Ubuntu Server* (the default). After a minute the installer prints:

```text
Confirmation is required to continue.
Continue with autoinstall? (yes|no)
```

Type `yes` and press Enter. The installer now runs on its own (10-20 minutes): you will see it partition the disk, install packages and finally power the VM off (`shutdown: poweroff`).

**F7. Detach both ISOs and start ubu1.** On this first boot cloud-init creates `learner` and writes the marker. Wait for the login prompt, then from the host:

```powershell
ssh-keygen -R 192.168.56.11
ssh -i $HOME/.ssh/c02_lab learner@192.168.56.11
```

You will be asked for the **key passphrase** (A5), not the password. If you skipped `ssh-keygen -R`, you get the host-key warning shown in lesson section 7.5: that is expected after a rebuild.

**F8. Check the rebuilt ubu1:**

```powershell
# host
scp -r 28_Curriculum_Development/02_Courses/02_Linux_Administration/labs learner@192.168.56.11:c02-labs
```

```bash
# rebuilt ubu1
cd ~/c02-labs/LAB02_Build_Ubu1_And_Rocky1_Then_Rebuild_Ubu1_From_Code
bash check.sh --rebuilt
```

```text
[sudo] password for learner:
PASS OS is Ubuntu 24.04.5 LTS
INFO kernel 6.8.0-87-generic
PASS hostname is ubu1
PASS host-only address 192.168.56.11/24 is configured
PASS default route via the NAT network exists
PASS DNS resolution works (internet through NAT)
PASS rocky1 (192.168.56.12) answers ping over the host-only network
PASS user learner exists (uid 1000)
PASS learner is in the sudo group
PASS root account is locked
PASS OpenSSH server is active (ssh.socket or ssh.service)
PASS package tree installed
PASS package bash-completion installed
PASS package vim installed
PASS package jq installed
PASS package tldr installed
PASS cloud-init finished (status: done)
PASS runcmd marker: ubu1 built by cloud-init on 2026-11-12T10:41:07Z
PASS autoinstall marker: ubu1 autoinstalled on 2026-11-12T10:33:52Z
RESULT: all checks passed
```

The `sudo` password is the one you hashed into the file. rocky1 must be running for the ping check.

**F9. Finish:** run `sudo apt update && sudo apt upgrade -y`, shut down, snapshot the new ubu1 as `01-base-installed`, and update the inventory: "Built from code? yes, date, `ubu1-autoinstall.yaml`, autoinstall".

## Validation

Your lab is complete when:

- [ ] `bash check.sh` on rocky1 ends with `RESULT: all checks passed`.
- [ ] `bash check.sh --rebuilt` on the **rebuilt** ubu1 ends with `RESULT: all checks passed`.
- [ ] Both servers have a snapshot `01-base-installed` taken after the rebuild.
- [ ] Your host holds `lab-inventory.md` (every field filled, no passwords in it), `ubu1-autoinstall.yaml`, `ubu1-user-data.yaml` and `seed.iso`.

`check.sh` checks: OS and version; hostname; the host-only address; a default route and DNS through NAT; a ping to the other server; `learner` exists and is in `sudo` or `wheel`; root is locked; the SSH server is active; the baseline packages; on ubu1 the two YAML files (no placeholders, valid schema) and `seed.iso` if present; with `--rebuilt`, cloud-init's status and both markers. It exits 1 if anything fails.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL no interface has 192.168.56.11/24` | The host-only address was not set in the installer, or it was set on the NAT adapter | Note the interface names with `ip -br link`. Ubuntu: edit the file in `/etc/netplan/` (usually `50-cloud-init.yaml`) with `sudo nano`, give the host-only interface `addresses: [192.168.56.11/24]`, then `sudo netplan apply` (netplan in depth: C02-L18). Rocky: `sudo nmcli connection modify enp0s8 ipv4.method manual ipv4.addresses 192.168.56.12/24 connection.autoconnect yes && sudo nmcli connection up enp0s8` |
| `FAIL ... does not answer` (peer ping) | The other VM is off, or its host-only adapter is attached to a different host-only network | Start it; in the hypervisor, both adapter 2 settings must name the same network |
| `FAIL cannot resolve the package mirror's name` | NAT adapter disconnected (C01-L06 "unplugged cable") or a gateway on the host-only adapter | Hypervisor: *Cable connected*; `ip route show default` must use the NAT interface |
| `FAIL root has a usable password` | A root password was set during install (Rocky) | `sudo passwd -l root` |
| `FAIL ... fails: cloud-init schema ...` | YAML error: a tab, wrong indentation, or a missing space after `-` or `:` | Run the printed command to see the line; compare with `files/` |
| The installer starts the normal interactive screens instead of asking to continue with autoinstall | `seed.iso` not attached, or attached as a hard disk | Attach it as an **optical** drive; `file seed.iso` on ubu1 must have said `'cidata'` |
| Autoinstall stops with an error screen | Usually a network or package failure during install | Press the option to view the error; check that adapter 1 is NAT and connected; fix the file, rebuild the seed and start again |
| `Permission denied (publickey,password)` after the rebuild | Wrong key file, or the public key line was damaged by the `sed` step | Log in on the console with the password; compare `~/.ssh/authorized_keys` with `c02_lab.pub` on the host |
| `sudo` rejects the password on the rebuilt ubu1 | The hash was made from a different password | Changing it needs the old password (`passwd`) or sudo, so you cannot fix it from the key session. Rebuild with a new hash, and next time test the password before destroying anything (C02-L23 shows how to regain access without a rebuild) |
| `check.sh` prints `SKIP hostname is ...` for every VM check | You ran it on a machine not named ubu1/rocky1 | Run it inside the VMs; for Multipass names, use the expected hostnames or read the SKIP lines as information |

## Cleanup

Do **not** delete the VMs: they are the course lab. Remove only the lab's work folder on each server:

```bash
cd ~/c02-labs/LAB02_Build_Ubu1_And_Rocky1_Then_Rebuild_Ubu1_From_Code
bash cleanup.sh
bash check.sh --cleaned
```

```text
removed /home/learner/c02-lab02
PASS /home/learner/c02-lab02 removed
```

The baseline packages stay installed on purpose. Keep the host copies of the YAML files and `seed.iso`: they are how you rebuild ubu1 next time. Delete old snapshots you no longer need.

## Stretch goals

- Rebuild ubu1 a second time and time it with a stopwatch. How much of the time is downloading? What could make it faster (C13 builds ready-made images with Packer)?
- Look at `/root/anaconda-ks.cfg` on rocky1 (`sudo less /root/anaconda-ks.cfg`): Anaconda wrote a Kickstart file describing your manual install. Compare its sections with the autoinstall file.
- On the rebuilt ubu1, read `/var/log/installer/autoinstall-user-data` and `/var/log/cloud-init-output.log`. Which file shows what the installer actually used, and which shows the first-boot commands?
- Launch a throwaway `ubu-test` with Multipass from `ubu1-user-data.yaml` and run `check.sh` on it with `C02_UBU1_IP` set.
