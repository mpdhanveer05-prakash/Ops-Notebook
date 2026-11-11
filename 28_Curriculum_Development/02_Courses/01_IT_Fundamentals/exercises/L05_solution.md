# C01-L05 Practical assignment: reference solution

Open only after you have a complete answer of your own. Version numbers and file names are those current in November 2026; a newer 24.04.x point release is equally correct.

## Build sheet: Ravi (Windows 11 Home, AMD Ryzen 5, 6 cores / 12 logical processors, 8 GB RAM, 48 GB free)

**Hypervisor:** VirtualBox 7.2 (Windows hosts package from virtualbox.org). Windows 11 Home has no Hyper-V.

**Before anything else: enable virtualisation.** Task Manager shows Virtualization: Disabled. Settings → System → Recovery → Advanced startup → Restart now → Troubleshoot → Advanced options → UEFI Firmware Settings → Restart. Find **SVM Mode** (often under Advanced → CPU Configuration), set it to Enabled, save and exit (often F10). Confirm Task Manager now shows Virtualization: Enabled.

**ISO:** `ubuntu-24.04.5.1-desktop-amd64.iso` from `https://releases.ubuntu.com/24.04/`, plus `SHA256SUMS` from the same folder.

**Checksum (PowerShell, in the Downloads folder):**
```powershell
(Get-FileHash .\ubuntu-24.04.5.1-desktop-amd64.iso).Hash -eq "<64-character hash from SHA256SUMS>"
```
A match prints `True`.

| Setting | Value | Justification |
|---|---|---|
| vCPUs | 2 | Half of 12 logical processors is 6, but RAM, not CPU, is Ravi's limit; the course size for an 8 GB host is 2 |
| RAM | 3,072 MB | 8,192 − 3,072 = 5,120 MB stays with Windows (≥ 4,096) |
| Disk | 25 GB dynamic | 48 − 25 − 6 (ISO) = 17 GB free in the worst case (≥ 10). A 30 GB disk would leave 12 GB, which is allowed but tight |
| Network | NAT | Internet through the host; VM not reachable from the network |

**Checks inside the guest:** `nproc` → `2`; `free -h` → total about 2.8Gi; `df -h /` → Size about 25G; `wget -q --spider https://ubuntu.com && echo "internet OK"` → `internet OK`.

## Build sheet: Mei (MacBook Pro, Apple M3, 8 cores, 16 GB RAM, 300 GB free)

**Hypervisor:** UTM (from mac.getutm.app), **Virtualize** → Linux, QEMU backend (leave Apple Virtualization unticked so snapshots work). No firmware step: Apple Silicon virtualisation is always available.

**ISO:** `ubuntu-24.04.5-desktop-arm64.iso` from `https://cdimage.ubuntu.com/releases/24.04/release/`, plus that folder's `SHA256SUMS`. Not the amd64 file.

**Checksum (Terminal, in Downloads):**
```bash
shasum -a 256 ubuntu-24.04.5-desktop-arm64.iso
```
The 64 characters printed must equal the hash on the `ubuntu-24.04.5-desktop-arm64.iso` line of `SHA256SUMS`.

| Setting | Value | Justification |
|---|---|---|
| vCPUs | 2 | Half of 8 cores is 4; course uses 4 only from 12 logical processors, so 2 |
| RAM | 4,096 MB | 16,384 − 4,096 = 12,288 MB stays with macOS |
| Disk | 30 GB | 300 − 30 − 6 = 264 GB free in the worst case |
| Network | Shared Network (NAT) | UTM's default NAT mode |

**After install:** shut down, clear the CD/DVD drive, start again; `sudo apt install -y spice-vdagent spice-webdavd`.

**Checks inside the guest:** `nproc` → `2`; `free -h` → total about 3.8Gi; `df -h /` → `/dev/vda2` with Size about 30G; `hostnamectl` → `Architecture: arm64`; Firefox loads a page.

## Appendix: own VM record

Must follow the section 4.10 format with real values: date, host, hypervisor and version, ISO name, first eight hash characters, every VM setting, guest details, the outputs of the checks, the snapshot name `clean-install`, and a one-line reason for the RAM and vCPU choice.

## Marking notes

- The two non-negotiables are the architecture match (arm64 for Mei) and the firmware step for Ravi. A sheet that misses either fails.
- Accept 30 GB for Ravi if the arithmetic (12 GB left) is shown; accept 4,096 MB for Ravi only if the sheet explicitly says to close other applications, since it leaves exactly the 4,096 MB minimum.
- Accept 4 vCPUs for Mei if justified as "half of 8"; the course default is 2.
- Expected `free -h` values within roughly ±0.2Gi of those shown are fine.
- Deduct if checks have no expected values, or if the checksum step compares hashes "by eye" without saying all 64 characters must match.
