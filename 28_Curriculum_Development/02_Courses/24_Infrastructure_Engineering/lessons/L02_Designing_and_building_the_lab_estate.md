---
id: C24-L02
title: "Designing and building the lab estate"
course: C24
module: C24-M1
lesson_number: 2
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

A reproducible lab estate built from code is both the tool for learning this course and a demonstration of infrastructure engineering practice. This lesson sizes, plans and builds a lab that fits a single host — Hyper-V on Windows 11 or KVM on Ubuntu — that mirrors the Brewbase scenario and can be rebuilt in under 30 minutes.

## 2. Prerequisites

- C24-L01: The enterprise infrastructure landscape
- C04-L05: Network topology design (for the address plan)
- C03-L02: Windows Server installation and initial configuration

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Size a lab host and plan VM placement within a fixed RAM and disk budget
2. Create segregated lab networks (management, servers, storage, DMZ) with routing and NAT on the host
3. Rebuild lab VMs from cloud images with cloud-init and record the estate in a source-of-truth file
4. Justify each lab design choice against its enterprise equivalent

## 4. Conceptual explanation

### Host sizing and overcommit budgets

The minimum recommended host for this course is 16 GB RAM; 32 GB is recommended. With nested virtualisation enabled, each nested VM typically needs:
- Rocky Linux 9 minimal: 1 GB RAM, 15 GB disk
- Ubuntu Server 24.04: 1 GB RAM, 15 GB disk
- Windows Server 2025 evaluation: 4 GB RAM, 60 GB disk
- Proxmox VE (nested): 4 GB RAM, 30 GB disk

**16 GB host plan (minimum):** Run 2–3 VMs per lab; keep them off when not in use. Some labs require VMs to be started in sequence.

**32 GB host plan (recommended):** Run 4–6 VMs simultaneously; most labs run with all VMs up at once.

**Disk:** A thin-provisioned 250 GB SSD allows all VMs to exist concurrently, since most will only use a fraction of their allocated size.

**CPU overcommit:** A 4-core/8-thread host can safely run 8–12 vCPUs across all VMs for lab purposes. CPU ready time (the percentage of time a vCPU waits for a physical core) stays acceptable under 10% for lab workloads.

### Enabling nested virtualisation

Nested virtualisation allows a VM to run its own hypervisor (needed for the Proxmox VE and Windows Server Failover Clustering labs).

**On Hyper-V (Windows host):**
```powershell
# Enable nested virtualisation for a VM named "proxmox-01"
# (VM must be off)
Set-VMProcessor -VMName "proxmox-01" -ExposeVirtualizationExtensions $true
```

**On KVM/libvirt (Linux host):**
```bash
# Enable nested virtualisation for Intel CPUs (persist across reboots)
echo "options kvm_intel nested=1" | sudo tee /etc/modprobe.d/kvm-intel.conf
sudo rmmod kvm_intel && sudo modprobe kvm_intel nested=1

# Verify
cat /sys/module/kvm_intel/parameters/nested  # Should print: 1

# For AMD CPUs:
echo "options kvm_amd nested=1" | sudo tee /etc/modprobe.d/kvm-amd.conf
```

### Lab networks (the address plan)

The lab reuses the C04 address plan with four segments:

| Network name | Subnet | VLAN | Purpose |
|---|---|---|---|
| Management | 10.0.254.0/24 | 10 | BMC/out-of-band, lab host SSH, monitoring |
| Servers | 10.0.1.0/24 | 20 | VM interfaces for application and AD traffic |
| Storage | 10.0.2.0/24 | 30 | iSCSI, NFS and backup traffic (dedicated for C24-M3) |
| DMZ | 10.0.100.0/24 | 40 | Internet-facing services (shops, external DNS) |

The lab host provides NAT for internet access from the servers network. The management network is host-only (no NAT) so it stays isolated from internet traffic.

**On Hyper-V:**
```powershell
# Create the lab virtual switches
New-VMSwitch -Name "Lab-Servers" -SwitchType Internal
New-VMSwitch -Name "Lab-Storage" -SwitchType Internal
New-VMSwitch -Name "Lab-Management" -SwitchType Private  # no NAT
New-VMSwitch -Name "Lab-External" -SwitchType External -NetAdapterName "Ethernet"

# Assign IP to the host adapter for the servers network (for NAT)
$adapter = Get-NetAdapter | Where-Object Name -Like "*Lab-Servers*"
New-NetIPAddress -IPAddress 10.0.1.1 -PrefixLength 24 -InterfaceIndex $adapter.IfIndex
New-NetNat -Name "LabNAT" -InternalIPInterfaceAddressPrefix "10.0.1.0/24"
```

**On KVM (Linux host):**
```bash
# Create bridges for the lab networks
# /etc/netplan/02-lab-bridges.yaml (Ubuntu host)
network:
  bridges:
    br-servers:
      addresses: [10.0.1.1/24]
    br-storage:
      addresses: [10.0.2.1/24]
    br-mgmt:
      addresses: [10.0.254.1/24]

# Enable NAT from servers network to internet
sudo iptables -t nat -A POSTROUTING -s 10.0.1.0/24 -j MASQUERADE
sudo sysctl -w net.ipv4.ip_forward=1
```

### Cloud images and cloud-init

Cloud images are pre-built minimal OS images designed for fast VM provisioning. They use cloud-init for first-boot configuration (hostname, SSH keys, users, packages, network).

**Rocky Linux 9 and Ubuntu 24.04 cloud images** are free downloads. They are significantly smaller than ISO installations (500 MB vs 1.5 GB) and start in under 60 seconds.

**Cloud-init configuration files:**
- `user-data`: users, SSH keys, packages, run commands
- `meta-data`: instance hostname and ID
- `network-config`: static IP, gateway, DNS

```yaml
# user-data for brew-orders01
#cloud-config
hostname: brew-orders01
manage_etc_hosts: true
users:
  - name: brewer
    sudo: ALL=(ALL) NOPASSWD:ALL
    ssh_authorized_keys:
      - ssh-ed25519 AAAA...your_key_here
packages:
  - vim
  - curl
  - python3
runcmd:
  - systemctl enable --now firewalld
  - dnf update -y
```

```yaml
# meta-data
instance-id: brew-orders01
local-hostname: brew-orders01
```

```yaml
# network-config (Rocky Linux 9 / Ubuntu 24.04 format)
version: 2
ethernets:
  enp1s0:
    addresses:
      - 10.0.1.20/24
    gateway4: 10.0.1.1
    nameservers:
      addresses: [10.0.1.10]  # AD DC for DNS
```

**Creating a cloud-init ISO (seed image) on Linux:**
```bash
genisoimage -output brew-orders01-seed.iso \
  -volid cidata -joliet -rock \
  user-data meta-data network-config
```

**Creating a cloud-init ISO on Windows (using PowerShell + oscdimg or WSL):**
```powershell
# Using WSL2
wsl genisoimage -output seed.iso -volid cidata -joliet -rock user-data meta-data network-config
```

### The source-of-truth inventory file

```yaml
# estate/inventory.yaml
---
lab_host:
  platform: hyper-v     # or kvm
  ram_gb: 32
  disk_gb: 500
  os: "Windows 11 Pro"

networks:
  servers:
    subnet: 10.0.1.0/24
    gateway: 10.0.1.1
    switch: Lab-Servers
  storage:
    subnet: 10.0.2.0/24
    gateway: 10.0.2.1
    switch: Lab-Storage
  management:
    subnet: 10.0.254.0/24
    switch: Lab-Management

vms:
  - name: brew-dc01
    template: win2025-eval
    networks: [servers, management]
    ip_servers: 10.0.1.10
    ip_mgmt: 10.0.254.10
    ram_gb: 4
    vcpu: 2
    disk_os_gb: 60
    role: active-directory-dc

  - name: brew-orders01
    template: rocky9-cloud
    networks: [servers, storage]
    ip_servers: 10.0.1.20
    ip_storage: 10.0.2.20
    ram_gb: 2
    vcpu: 2
    disk_os_gb: 20
    role: orders-api

  - name: brew-web01
    template: ubuntu2404-cloud
    networks: [servers, storage]
    ip_servers: 10.0.1.30
    ip_storage: 10.0.2.30
    ram_gb: 2
    vcpu: 2
    disk_os_gb: 20
    role: web-server

  - name: brew-storage01
    template: rocky9-cloud
    networks: [servers, storage, management]
    ip_servers: 10.0.1.40
    ip_storage: 10.0.2.10
    ip_mgmt: 10.0.254.40
    ram_gb: 2
    vcpu: 2
    disk_os_gb: 20
    disk_data_gb: 100  # extra disk for iSCSI/NFS
    role: storage-server
```

### Low-spec strategy

On a 16 GB host, run only the VMs required for the current lab:
- **Storage labs (M3)**: brew-storage01 + one Linux client
- **AD labs (M4)**: brew-dc01 + 1–2 Linux servers
- **HA labs (M6)**: 3 × Linux VMs (2 nodes + 1 for the QDevice)
- **Keep Windows Server VMs off** when doing Linux-only labs (saves 4–8 GB RAM)

## 5. Architecture and working principles

```mermaid
graph TD
    HOST["Lab Host (Windows 11 / Ubuntu)\n32 GB RAM, 500 GB SSD"]
    SW_SRV["Lab-Servers\n10.0.1.0/24"]
    SW_STG["Lab-Storage\n10.0.2.0/24"]
    SW_MGMT["Lab-Management\n10.0.254.0/24"]

    DC01["brew-dc01\nAD DC, DNS\n10.0.1.10"]
    ORDERS["brew-orders01\nOrders API\n10.0.1.20"]
    WEB01["brew-web01\nWeb Server\n10.0.1.30"]
    STOR01["brew-storage01\niSCSI / NFS\n10.0.2.10"]

    HOST --> SW_SRV & SW_STG & SW_MGMT
    SW_SRV --> DC01 & ORDERS & WEB01 & STOR01
    SW_STG --> ORDERS & WEB01 & STOR01
    SW_MGMT --> DC01 & STOR01

    style HOST fill:#1565c0,color:#fff
    style DC01 fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The lab that survived a complete rebuild:** A training team at a GCC consultancy built their instructor lab from hand-configured VMs. When a hypervisor disk failed, 3 days of rebuilding followed — no cloud-init, no inventory file, no documented network plan. The rebuild was done from memory and was subtly wrong in ways that broke 2 of the 8 course labs. After the incident, the team rebuilt everything from code (Terraform for local VMs, cloud-init configs in Git). The next disk failure was a 45-minute restore.

**The wrong nested virtualisation flag:** An engineer enabling Proxmox VE as a nested VM forgot to set `-ExposeVirtualizationExtensions` on the Hyper-V VM. The Proxmox installation succeeded, but all Proxmox VMs failed to start with `KVM is disabled for this virtual machine`. The fix is one PowerShell line and a VM restart — but only after spending 45 minutes checking the Proxmox logs.

## 7. Technical demonstration

```bash
# Provision a Rocky Linux 9 VM from a cloud image on KVM
# (run on the Linux lab host)

# Download the Rocky Linux 9 cloud image (GenericCloud)
wget https://download.rockylinux.org/pub/rocky/9/images/x86_64/Rocky-9-GenericCloud.latest.x86_64.qcow2

# Resize the image to 20 GB
qemu-img resize Rocky-9-GenericCloud.latest.x86_64.qcow2 20G

# Create the cloud-init seed ISO
cat > user-data << 'EOF'
#cloud-config
hostname: brew-orders01
users:
  - name: brewer
    sudo: ALL=(ALL) NOPASSWD:ALL
    ssh_authorized_keys:
      - ssh-ed25519 AAAA...your_key_here
EOF
echo "instance-id: brew-orders01" > meta-data
echo "local-hostname: brew-orders01" >> meta-data
genisoimage -output seed.iso -volid cidata -joliet -rock user-data meta-data

# Create the VM
virt-install \
  --name brew-orders01 \
  --ram 2048 \
  --vcpus 2 \
  --disk path=Rocky-9-GenericCloud.latest.x86_64.qcow2,format=qcow2 \
  --disk path=seed.iso,device=cdrom \
  --os-variant rocky9 \
  --network bridge=br-servers \
  --noautoconsole \
  --import

# Wait and SSH in
sleep 60
ssh brewer@10.0.1.20
```

```powershell
# Provision the same VM on Hyper-V (Windows host)
# Requires: Rocky Linux 9 cloud image converted to VHDX

# Convert qcow2 to VHDX (requires qemu-img in PATH via WSL or standalone install)
wsl qemu-img convert -f qcow2 -O vhdx Rocky-9-GenericCloud.latest.x86_64.qcow2 rocky9-cloud.vhdx
wsl qemu-img resize rocky9-cloud.vhdx 20G

# Create VM
$vmName = "brew-orders01"
New-VM -Name $vmName -Generation 2 -MemoryStartupBytes 2GB -SwitchName "Lab-Servers" `
  -VHDPath "C:\VMs\$vmName\rocky9-cloud.vhdx"
Set-VMProcessor -VMName $vmName -Count 2
# Attach cloud-init ISO
Add-VMDvdDrive -VMName $vmName -Path "C:\VMs\$vmName\seed.iso"
# Disable Secure Boot for Linux
Set-VMFirmware -VMName $vmName -SecureBootTemplate MicrosoftUEFICertificateAuthority
Start-VM -Name $vmName
```

## 8. Hands-on lab

**Lab C24-LAB02: Stand up the Brewbase lab estate skeleton**

Build the four lab networks, provision brew-dc01 (Windows Server 2025 eval), brew-orders01 (Rocky Linux 9) and brew-web01 (Ubuntu 24.04) from cloud images with cloud-init, and record the estate in `estate/inventory.yaml`.

**Success criteria** (checked by a validation playbook):
- All three VMs respond to SSH (or WinRM for brew-dc01) on their configured IPs
- Each VM is on the correct network segment (ping from servers network; ping from storage network where configured)
- `estate/inventory.yaml` exists and validates against the schema
- Nested virtualisation is enabled on the host (output of `cat /sys/module/kvm_intel/parameters/nested` or PowerShell equivalent)

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Nested virtualisation not enabled before creating the Proxmox VM | Proxmox VMs fail with "KVM is disabled" | `Set-VMProcessor -ExposeVirtualizationExtensions $true` (Hyper-V) or verify `kvm_intel nested=1` (KVM); VM must be off |
| Cloud-init seed ISO missing or wrong volume label | VM boots but ignores cloud-init; no SSH key injected | ISO must be created with `-volid cidata`; check VM console for "DataSourceNoCloud" error |
| Wrong network bridge or switch attached to VM | VM gets no IP or gets an IP from the wrong subnet | Verify switch name in Hyper-V or bridge name in virsh, then reattach the NIC |
| Generation 1 VM used for Linux on Hyper-V | Poor performance; may not boot modern kernels reliably | Use Generation 2 for all Linux VMs; disable Secure Boot (use "Microsoft UEFI Certificate Authority" template) |

## 10. Best practices

1. **Build from code** — cloud-init configs and VM provisioning scripts belong in version control; rebuilding the lab takes minutes, not days.
2. **Keep the inventory YAML accurate** — the validation playbook reads it; every new VM gets an inventory entry before it starts.
3. **Name VMs consistently** — `brew-<role><seq>` (e.g., `brew-dc01`, `brew-orders01`) matches the enterprise naming convention and feeds Ansible inventory.
4. **Use thin-provisioned disks** — 20 GB thin-provisioned uses only 2–3 GB on the host until actual data fills it; thin provisioning is the default on most hypervisors.
5. **Enable nested virtualisation before creating any VM that will host VMs** — it cannot be changed while the VM is running.

## 11. Knowledge check

1. Cloud-init's `user-data` file configures which of the following?
   a) The VM's virtual hardware (CPU, memory, disk)
   b) First-boot OS configuration: hostname, users, SSH keys, packages and commands to run; the seed ISO (with volume label `cidata`) delivers this to the VM on first boot; subsequent boots do not re-run cloud-init unless `/var/lib/cloud/instance/` is cleared
   c) The VM's network switch attachment
   d) The hypervisor's CPU overcommit ratio

2. Nested virtualisation on KVM is enabled by:
   a) Installing the `qemu-kvm-nested` package
   b) Passing `nested=1` to the `kvm_intel` (or `kvm_amd`) kernel module; this tells the host to expose the CPU virtualisation flag (`VMXE`) to guest VMs, allowing them to run their own hypervisor; without this, the guest hypervisor sees no hardware virtualisation support
   c) Creating a VM with `--nested=true` in virt-install
   d) Installing Proxmox VE on the host

3. The storage network (10.0.2.0/24) is on a separate switch/bridge from the servers network because:
   a) iSCSI and NFS require a different IP subnet
   b) Storage traffic (iSCSI, NFS, backup) is high-bandwidth and should not compete with application and management traffic; dedicated storage networks also improve security (only storage clients and servers are on the segment) and allow jumbo frames (MTU 9000) without affecting other traffic
   c) Hypervisors cannot handle iSCSI traffic on the same interface as application traffic
   d) Linux requires separate network interfaces for different protocols

4. A 16 GB RAM lab host should handle the C24 HA labs (which need 3 VMs) by:
   a) Purchasing more RAM before starting the course
   b) Using the low-spec strategy: start only the VMs needed for the current lab (2 × HA nodes + 1 × QDevice = 3 × 1–2 GB each, leaving at least 10 GB for the host OS and hypervisor overhead); shut down VMs from earlier labs; use thin-provisioned disks so storage is not the constraint
   c) Running all VMs simultaneously and accepting degraded performance
   d) Using a cloud provider instead of local VMs

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a PowerShell script (for Hyper-V hosts) or a Bash script (for KVM hosts) that reads `estate/inventory.yaml` and provisions all VMs listed with the correct CPU, RAM, networks and cloud-init seed ISO. The script should be idempotent (running it twice does not create duplicates).
2. Write a validation Ansible playbook that pings every VM defined in `estate/inventory.yaml` by its inventory IP and prints a table showing: hostname, IP, role and ping result. The playbook should fail (exit non-zero) if any VM is unreachable.
3. Research qcow2 (QEMU Copy-On-Write version 2) versus VHDX (Hyper-V virtual disk). What are the technical differences in snapshot implementation? Which supports online shrinking? How do you convert between formats? Write a comparison table.

## 13. Lesson summary

The lab estate uses cloud images and cloud-init for fast, reproducible VM provisioning from code. The four-network design (management, servers, storage, DMZ) mirrors enterprise practice and isolates different traffic types. Nested virtualisation (one flag on Hyper-V, one kernel module parameter on KVM) enables the Proxmox and clustering labs. The source-of-truth inventory YAML drives both the provisioning scripts and the Ansible inventory, so the lab can be rebuilt from scratch in under 30 minutes. On a 16 GB host, the low-spec strategy (run only current-lab VMs) makes all labs achievable.

## 14. Further learning

- [Rocky Linux GenericCloud images](https://rockylinux.org/download/) — cloud images for quick VM provisioning
- [Ubuntu cloud images](https://cloud-images.ubuntu.com/) — official cloud-init images
- [cloud-init documentation](https://cloudinit.readthedocs.io/) — user-data reference
- [Hyper-V PowerShell module](https://learn.microsoft.com/en-us/powershell/module/hyper-v/) — New-VM, Set-VMProcessor, etc.
- [libvirt documentation](https://libvirt.org/docs.html) — virsh and virt-install reference
