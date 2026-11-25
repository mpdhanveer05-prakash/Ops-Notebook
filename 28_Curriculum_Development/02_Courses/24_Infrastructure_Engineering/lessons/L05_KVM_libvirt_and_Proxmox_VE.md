---
id: C24-L05
title: "KVM, libvirt and Proxmox VE"
course: C24
module: C24-M2
lesson_number: 5
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 210
---

## 1. Lesson introduction

KVM (Kernel-based Virtual Machine) is the hypervisor built into the Linux kernel, used by most Linux infrastructure teams and all major cloud providers (AWS Nitro, Google Cloud, Azure on some instance types). libvirt is the management layer on top of KVM. Proxmox VE is an enterprise-grade open-source platform built on KVM and LXC that adds clustering, web-based management and integrated backup. This lesson covers creating and managing VMs on both, then diagnosing a broken environment.

## 2. Prerequisites

- C24-L03: How hypervisors work
- C02 Linux Administration (general Linux proficiency)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create and manage KVM virtual machines with virt-install, virsh, storage pools and bridged networks
2. Install Proxmox VE as a nested VM and run VMs and LXC containers from its web interface and qm/pct CLIs
3. Explain Proxmox clustering (corosync quorum) and built-in backup and replication options
4. Diagnose VMs that fail to start or have no network

## 4. Conceptual explanation

### The KVM/QEMU/libvirt stack

- **KVM** (`/dev/kvm`): a Linux kernel module that provides hardware-accelerated virtualisation. The kernel becomes the hypervisor.
- **QEMU**: a machine emulator that provides virtual device models (NIC, disk, USB, etc.) for KVM VMs. QEMU is the process that runs each VM; KVM provides the CPU acceleration.
- **libvirt**: a management daemon (`libvirtd`) that wraps QEMU/KVM (and other hypervisors) with a consistent API. `virsh` is the CLI; `virt-manager` is a GUI.

A KVM VM is a QEMU process with KVM acceleration. The command `virsh start myvm` causes libvirtd to run a QEMU process with the VM's XML configuration.

### virsh essential commands

```bash
# List VMs
virsh list --all         # all VMs (running and stopped)
virsh list               # running only

# Start, stop, force-stop
virsh start brew-orders01
virsh shutdown brew-orders01   # graceful ACPI shutdown
virsh destroy brew-orders01    # force stop (like pulling the power)

# VM configuration (XML)
virsh dumpxml brew-orders01 > brew-orders01.xml   # export config
virsh edit brew-orders01                           # edit in $EDITOR
virsh define brew-orders01.xml                     # apply config changes

# Console access
virsh console brew-orders01   # serial console (Ctrl+] to exit)

# Check resource usage
virsh dominfo brew-orders01
virsh domstats brew-orders01
```

### virt-install: provisioning from cloud images

```bash
# Provision Rocky Linux 9 from a cloud image with cloud-init
virt-install \
  --name brew-orders01 \
  --ram 2048 \
  --vcpus 2 \
  --disk path=/var/lib/libvirt/images/brew-orders01.qcow2,format=qcow2,size=20 \
  --os-variant rocky9 \
  --network bridge=br-servers,model=virtio \
  --cloud-init user-data=/root/cloud-init/brew-orders01/user-data,meta-data=/root/cloud-init/brew-orders01/meta-data,network-config=/root/cloud-init/brew-orders01/network-config \
  --noautoconsole \
  --import  # import existing disk rather than installing
```

For the `--cloud-init` flag to work (libvirt 7.0+), no separate ISO is needed — libvirt creates the seed image internally. For older libvirt, generate the seed ISO manually (see L02).

```bash
# Check cloud-init progress
virsh console brew-orders01
# Wait for: "[  OK  ] Finished Apply the settings specified in cloud-config"
```

### Storage pools and volumes

Storage pools are libvirt's abstraction for collections of disk images. The default pool is `/var/lib/libvirt/images` (directory type). Enterprise pools use LVM, Ceph or iSCSI.

```bash
# List pools and their state
virsh pool-list --all
virsh pool-info default

# List volumes in the default pool
virsh vol-list default

# Create a new pool on a dedicated partition (LVM type)
virsh pool-define-as brewbase-pool logical --target /dev/vg-vms
virsh pool-build brewbase-pool
virsh pool-start brewbase-pool
virsh pool-autostart brewbase-pool

# Create a volume
virsh vol-create-as brewbase-pool brew-orders01-data.qcow2 50G --format qcow2

# Delete a volume
virsh vol-delete brew-orders01-data.qcow2 --pool brewbase-pool
```

### Networks: NAT vs bridge vs macvtap

```bash
# List libvirt networks
virsh net-list --all

# The default libvirt network (NAT, 192.168.122.0/24)
virsh net-info default
# type: nat; bridge: virbr0; active: yes

# For the Brewbase lab: use Linux bridges (defined in netplan/systemd-networkd)
# NOT libvirt-managed networks — that way the bridges persist after libvirtd restarts
```

**Bridge vs NAT vs macvtap:**
- **NAT (libvirt default)**: VMs get private IPs (192.168.122.x); host NATs them to the outside. Good for outbound internet; external hosts cannot initiate connections to VMs without port forwarding.
- **Bridge (Linux bridge / br-servers)**: VMs appear on the same L2 network as the host. Each VM gets an IP on the physical subnet. Best for lab networks and production.
- **macvtap**: VM NICs get MAC addresses visible to the physical switch; no host bridge needed. The host cannot communicate with VMs over macvtap (Linux limitation). Useful for VMs that need to appear directly on the physical network.

### VLAN tagging on KVM

```xml
<!-- VM XML snippet: add a VLAN-tagged interface on br-servers -->
<interface type='bridge'>
  <source bridge='br-servers'/>
  <vlan>
    <tag id='20'/>
  </vlan>
  <model type='virtio'/>
</interface>
```

Or when defining on the bridge level (Linux bridge + VLAN):
```bash
# Add VLAN 20 sub-interface on the bridge (host-level)
ip link add link br-servers name br-servers.20 type vlan id 20
ip addr add 10.0.1.1/24 dev br-servers.20
```

### Proxmox VE overview

Proxmox Virtual Environment (Proxmox VE) is a Debian-based platform that wraps KVM (for VMs) and LXC (for containers) with:
- A web management interface (port 8006)
- Integrated backup and restore (vzdump)
- Proxmox Cluster File System (pmxcfs) for cluster configuration
- Corosync for cluster membership and quorum
- Proxmox Backup Server integration

Proxmox VE is free and open source (AGPL). A subscription provides enterprise repositories and commercial support, but the community repository works for labs and non-critical production.

**Installing Proxmox VE as a nested VM** (for the C24 lab):
1. Download the Proxmox VE ISO from proxmox.com
2. Create a VM with nested virtualisation enabled (C24-L02)
3. Install Proxmox VE in the VM — it installs Debian + the Proxmox packages
4. After install, access the web UI at `https://10.0.1.50:8006`

### Proxmox qm (VM management) CLI

```bash
# Create a VM (Proxmox-side, run on the PVE host or via SSH)
qm create 101 \
  --name brew-orders01-nested \
  --memory 2048 \
  --cores 2 \
  --net0 virtio,bridge=vmbr0 \
  --scsi0 local-lvm:20 \
  --ide2 local:iso/rocky9-cloud.iso,media=cdrom \
  --boot order=scsi0 \
  --ostype l26

# Start and stop
qm start 101
qm stop 101
qm shutdown 101  # graceful

# Status
qm list
qm status 101

# Console (VNC through web UI, or serial)
qm terminal 101
```

### Proxmox pct (LXC container management)

LXC containers share the host kernel but have isolated filesystem, network and process namespaces. They are lighter than VMs (no hypervisor overhead) but less isolated.

```bash
# List templates
pveam list local

# Download a template
pveam update
pveam download local debian-12-standard_12.7-1_amd64.tar.zst

# Create an LXC container
pct create 200 local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst \
  --hostname brew-container01 \
  --memory 512 \
  --net0 name=eth0,bridge=vmbr0,ip=10.0.1.60/24,gw=10.0.1.1 \
  --storage local-lvm \
  --rootfs local-lvm:8 \
  --unprivileged 1

# Start and exec
pct start 200
pct exec 200 -- bash -c "hostname && ip a"
```

### Proxmox clustering: corosync quorum

A Proxmox cluster uses **Corosync** for membership and quorum. For a cluster to function:
- More than half the nodes must be online (quorum)
- With 2 nodes, losing one node means no quorum — the cluster cannot operate

**Two-node clusters need a QDevice** (a lightweight third node acting as a tiebreaker):
```bash
# On a small VM acting as the QDevice (not a Proxmox node)
apt install corosync-qnetd corosync-qdevice

# On both Proxmox nodes (after the cluster exists)
pvecm qdevice setup <qdevice-ip>
```

**Why quorum matters:** A split-brain (both nodes think they are the primary) can corrupt shared storage. Quorum ensures only one side operates when the other is unreachable.

### vzdump backups

```bash
# Backup VM 101 to local backup storage
vzdump 101 --storage local --compress zstd --mode snapshot

# List backups
pvesm list local | grep vzdump

# Restore
qmrestore /var/lib/vz/dump/vzdump-qemu-101-....vma.zst 102 --storage local-lvm
```

Proxmox Backup Server (PBS) is a companion product that provides incremental, deduplicated backups for Proxmox VMs and containers. PBS integration is configured in the Proxmox web UI under Datacenter → Storage.

## 5. Architecture and working principles

```mermaid
graph TD
    KERNEL["Linux Kernel\n(KVM module loaded)"]
    LIBVIRT["libvirtd\n(management daemon)"]
    QEMU1["QEMU process\n(brew-orders01)"]
    QEMU2["QEMU process\n(brew-web01)"]
    BRIDGE["br-servers\n(Linux bridge)"]
    PVE["Proxmox VE\n(web UI :8006)"]

    KERNEL --> QEMU1 & QEMU2
    LIBVIRT --> QEMU1 & QEMU2
    QEMU1 & QEMU2 --> BRIDGE
    PVE --> KERNEL

    style KERNEL fill:#1565c0,color:#fff
    style PVE fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The bridge that wasn't there:** An engineer set up KVM VMs to use a bridge `br-servers`, which was defined in a netplan config. After a host reboot, all VM NICs showed no network. The bridge had not been created because the netplan config had a syntax error that only surfaced on boot (the error was silently ignored during initial `netplan apply`). The diagnostic: `ip link show br-servers` returns "Device not found". Fix: `netplan apply` to surface the error, then correct the netplan YAML.

**The Proxmox two-node cluster without a QDevice:** A small company ran a 2-node Proxmox cluster for a development environment. When the network between the nodes was interrupted briefly (a switch reboot), both nodes lost quorum, fenced themselves, and stopped all VMs. No VMs were running; all developers were blocked. The fix: add a QDevice on a small VM — with 3 voting members, one node loss does not remove quorum.

**The nested VM that wouldn't start:** An engineer created a Proxmox nested VM on a KVM host but forgot to enable `kvm_intel nested=1`. All VMs created inside Proxmox failed to start with "TASK ERROR: start failed: msg: KVM is disabled for virtual machine." Fix: enable nested virtualisation on the outer KVM host (requires the outer VM to be shut down and restarted with the flag set).

## 7. Technical demonstration

```bash
# Diagnose VMs that fail to start or have no network

# --- VM won't start ---
# Step 1: Check error from virsh
virsh start brew-orders01
# Error: Failed to start domain: ... error: cannot access bridge 'br-servers': No such device

# Step 2: Check if bridge exists
ip link show br-servers

# Step 3: Check for bridge in systemd-networkd / netplan
cat /etc/netplan/*.yaml | grep br-servers
networkctl status br-servers

# Step 4: Create missing bridge (temporary)
ip link add name br-servers type bridge
ip link set br-servers up
ip addr add 10.0.1.1/24 dev br-servers
# (make permanent in netplan)

# --- VM started but no network ---
# Step 1: Check VM NIC config
virsh dumpxml brew-orders01 | grep -A 10 '<interface'
# Look for bridge name and model type

# Step 2: Check cloud-init ran (if applicable)
virsh console brew-orders01
# Press Enter; look for IP assignment in login prompt

# Step 3: Check IP inside VM
virsh qemu-agent-command brew-orders01 '{"execute":"guest-network-get-interfaces"}' 2>/dev/null \
  || echo "QEMU guest agent not installed"

# Step 4: Check libvirt network
virsh net-list --all
virsh net-dhcp-leases default   # for NAT networks

# --- Storage pool full ---
virsh pool-info default
# State: running, Capacity: 250.00 GiB, Allocation: 248.95 GiB
# Fix: add disk, extend VG, or move images
```

## 8. Hands-on lab

**Lab C24-LAB05: The new KVM host will not run the shop VMs** (broken-environment lab)

Build two VMs with virt-install and cloud-init on a bridged network, then install Proxmox VE nested and deploy a VM and an LXC container from a template. A fault script then:
1. Disables nested virtualisation (the outer KVM VM's flag)
2. Deletes the bridge definition
3. Fills the default storage pool to 100%

Diagnose why VMs will not start or get no IP address and fix each fault.

**Success criteria:**
- All virsh-managed VMs running with correct IPs on br-servers
- Proxmox VE accessible at `https://10.0.1.50:8006`
- One VM and one LXC container running inside Proxmox
- All three faults diagnosed with evidence from logs/commands

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using `virsh net-define` for lab bridges instead of system-level bridges | libvirt creates its own network (NAT by default); VMs are on the wrong subnet | Define bridges in netplan or systemd-networkd; use `--network bridge=br-servers` in virt-install |
| Proxmox 2-node cluster without QDevice | Both nodes fence themselves on network interruption | Add a QDevice on a small VM; check with `pvecm status` |
| `virsh destroy` instead of `virsh shutdown` | Force stop may corrupt the guest filesystem if data was being written | Use `virsh shutdown` for graceful stop; `virsh destroy` only when the guest is unresponsive |
| storage pool full | New VMs cannot start; disk I/O errors in guests | Monitor pool allocation with `virsh pool-info`; alert at 80% |

## 10. Best practices

1. **Define lab bridges in netplan/systemd-networkd, not libvirt** — system-level bridges persist across libvirtd restarts and OS reboots.
2. **Use `virsh shutdown` before `virsh destroy`** — give the guest a chance to flush writes.
3. **Monitor storage pool allocation** — alert at 80%; qcow2 thin images can fill up faster than expected under heavy writes.
4. **Proxmox 2-node clusters always need a QDevice** — a 2-node cluster without a QDevice will split-brain on any network interruption.
5. **Enable nested virtualisation before creating any VM that hosts VMs** — it cannot be changed while the outer VM is running.

## 11. Knowledge check

1. The difference between `virsh shutdown` and `virsh destroy` is:
   a) `virsh destroy` permanently deletes the VM
   b) `virsh shutdown` sends an ACPI power-off signal to the guest OS, allowing it to flush writes and unmount filesystems gracefully (like pressing the power button); `virsh destroy` immediately terminates the QEMU process (like pulling the power cord), which can corrupt the guest filesystem if writes were in progress
   c) `virsh shutdown` only works on Windows VMs
   d) `virsh destroy` removes the VM's storage files

2. A libvirt storage pool of type "dir" (directory) differs from type "logical" (LVM) in that:
   a) Directory pools are faster than LVM pools
   b) A directory pool stores VM disk images as files in a directory (each image is a qcow2 or raw file on the host filesystem); an LVM pool allocates logical volumes from a volume group as block devices — LVM volumes have better performance for database workloads (direct block I/O, no filesystem overhead) but cannot be thinly provisioned like qcow2 files
   c) LVM pools are only available on VMware
   d) Directory pools require NFS

3. Proxmox corosync quorum prevents split-brain by:
   a) Encrypting cluster traffic between nodes
   b) Requiring that more than half the voting members agree before the cluster can perform operations; a 2-node cluster losing connectivity has 1 vote on each side — neither side has quorum (> 1 of 2 votes) — so both nodes fence VMs rather than risk both sides writing to shared storage simultaneously; a QDevice adds a third vote to break the tie
   c) Using a floating IP to designate the primary node
   d) Synchronising storage between nodes before accepting writes

4. `virt-install --cloud-init` (libvirt 7.0+) differs from manually creating a seed ISO in that:
   a) `--cloud-init` does not support the meta-data file
   b) libvirt creates the cloud-init seed ISO internally and attaches it to the VM as a temporary CD-ROM; after cloud-init completes on first boot, the ISO is detached automatically; with a manual seed ISO, the administrator must remember to eject and delete the ISO after provisioning — forgetting leaves a confusing CD-ROM device in the VM configuration
   c) `--cloud-init` requires a subscription to Red Hat
   d) Manual seed ISOs cannot set static IPs

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a Bash script that reads the `estate/inventory.yaml` file and provisions all Linux VMs listed using `virt-install`. For each VM, it should: download the cloud image if not present, resize it, create the cloud-init seed ISO, and run `virt-install`. The script must be idempotent.
2. Write a Bash script that produces a health report for all VMs managed by libvirt, including: VM name, state, allocated RAM, vCPU count, storage pool usage, and whether the guest agent is responding. Format as a table.
3. Research the differences between Proxmox VE LXC containers and Docker containers. Both use Linux namespaces and cgroups. What makes an LXC container feel like a "full VM" while a Docker container feels like a "process"? Can you run Docker inside an LXC container? Under what circumstances?

## 13. Lesson summary

KVM is a Linux kernel module that provides hardware-accelerated virtualisation; QEMU provides device emulation; libvirt (`libvirtd` and `virsh`) manages them. VMs are provisioned with `virt-install` using cloud images and cloud-init for fast, scriptable deployment. Storage pools abstract disk storage (directory for file-based, LVM for block); bridges (defined at the OS level, not libvirt level) provide stable L2 networking. Proxmox VE wraps KVM and LXC with a web UI, integrated vzdump backups and Corosync-based clustering. Two-node Proxmox clusters require a QDevice to avoid split-brain on network interruption. The most common failures are: missing bridge on host restart, storage pool full, and nested virtualisation not enabled.

## 14. Further learning

- [libvirt documentation](https://libvirt.org/docs.html) — virsh, storage, networking reference
- [Proxmox VE documentation](https://pve.proxmox.com/pve-docs/) — official reference
- [KVM performance tuning](https://www.linux-kvm.org/page/Tuning_KVM)
- [virt-manager](https://virt-manager.org/) — GUI for libvirt
