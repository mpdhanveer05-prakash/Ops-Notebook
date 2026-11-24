---
id: C18-L11
title: "Virtual machines and scale sets"
course: C18
module: C18-M3
lesson_number: 11
status: draft
validated_on: null
level: beginner
type: hands-on
estimated_minutes: 135
---

## 1. Lesson introduction

Azure Virtual Machines (VMs) are the foundation of the compute tier. While Brewbase targets containers, understanding VMs is essential: Container Apps and AKS nodes run on them, the inventory-api may need a lift-and-shift VM phase, and troubleshooting a container orchestrator often requires SSH into the underlying node. Virtual Machine Scale Sets (VMSS) add auto-scaling, rolling upgrades, and zone redundancy. This lesson covers VM creation, sizing, SSH via Bastion, and a basic scale set for the Brewbase web tier.

## 2. Prerequisites

- Completed L06-L07 (VNet, subnets, Bastion subnet)
- Contributor on `app-rg`

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create a Linux VM in a specific subnet without a public IP
2. Connect via Azure Bastion (no public IP required)
3. Choose the right VM size for a given workload
4. Create a VMSS with auto-scale rules
5. Perform a rolling upgrade on a VMSS

## 4. Conceptual explanation

### VM sizes

Azure VM sizes follow the naming pattern `<family><vCPUs>_<sub-family>`:

| Series | Purpose | Example |
|---|---|---|
| **B** | Burstable, low-cost dev/test | `B2s` |
| **D** | General-purpose | `D2s_v5` |
| **E** | Memory-optimised | `E4s_v5` |
| **F** | Compute-optimised | `F4s_v2` |
| **N** | GPU | `NC6s_v3` |

Brewbase dev uses `B2s` (2 vCPU, 4 GB RAM, ~$0.05/hr). Production uses `D4s_v5`.

### Azure Bastion

Azure Bastion provides SSH and RDP access to VMs without public IPs. The Bastion instance lives in `AzureBastionSubnet` (minimum `/27`). Traffic goes: Browser → TLS to Bastion endpoint → SSH to VM's private IP. No public IP on the VM, no open port 22 to the internet.

### VM scale sets

A VMSS manages a group of identical VMs:
- **Flexible orchestration** — VMs are independent; recommended for most workloads
- **Uniform orchestration** — all VMs are identical instances of one model
- **Auto-scale** — scale out when CPU > 70 %; scale in when CPU < 30 %
- **Rolling upgrade policy** — update VMs in batches; unhealthy VMs are paused

### Managed disks

- **Standard HDD** — backup, low-cost archival
- **Standard SSD** — dev/test web servers
- **Premium SSD** — production databases, latency-sensitive workloads
- **Ultra disk** — high-throughput transactional databases

Brewbase dev VMs use Standard SSD. Production uses Premium SSD for the app tier.

## 5. Architecture and working principles

```mermaid
graph TD
    Browser[Browser] -->|TLS 443| Bastion[Azure Bastion\nAzureBastionSubnet]
    Bastion -->|SSH 22| VM1[Brewbase web VM 1\napp-subnet 10.10.2.4]
    Bastion -->|SSH 22| VM2[Brewbase web VM 2\napp-subnet 10.10.2.5]
    LB[Standard Load Balancer] --> VM1
    LB --> VM2
    VM1 --> DB[PostgreSQL\ndata-subnet]
    VM2 --> DB
    VMSS[VM Scale Set\napp-subnet] -->|auto-scale| VM3[VM instance 3]
    VMSS -->|auto-scale| VM4[VM instance 4]
```

## 6. Real-world engineering examples

**Public IP proliferation:** A startup deployed one VM per developer with a public IP each. After a security audit, they found 23 VMs with open port 22 to `0.0.0.0/0`. Azure Bastion replaced all public IPs and all SSH NSG rules.

**Scale set rolling upgrade:** An e-commerce company needed to deploy a new app version to 50 VMs without downtime. The VMSS rolling upgrade policy updated 20 % of VMs at a time, with health probes confirming each batch before continuing.

**Brewbase context:** The dev environment uses a single `B2s` VM for initial testing. When load testing begins, it is replaced with a VMSS with two initial instances and auto-scale rules.

## 7. Technical demonstration

```bash
RG="brewbase-dev-app-rg"
LOC="eastus"

# 1. Create a Linux VM (no public IP, in app-subnet)
az vm create \
  --resource-group $RG \
  --name brewbase-dev-web-vm01 \
  --image Ubuntu2204 \
  --size Standard_B2s \
  --vnet-name brewbase-dev-vnet \
  --subnet app-subnet \
  --vnet-resource-group brewbase-dev-network-rg \
  --no-wait \
  --public-ip-address "" \
  --nsg "" \
  --admin-username azureuser \
  --generate-ssh-keys \
  --tags env=dev team=platform project=brewbase

# 2. Create Azure Bastion (requires AzureBastionSubnet with /27)
az network public-ip create \
  --resource-group brewbase-dev-network-rg \
  --name brewbase-bastion-pip \
  --sku Standard --allocation-method Static --location $LOC \
  --tags env=dev team=platform project=brewbase

az network bastion create \
  --resource-group brewbase-dev-network-rg \
  --name brewbase-dev-bastion \
  --public-ip-address brewbase-bastion-pip \
  --vnet-name brewbase-dev-vnet \
  --location $LOC

# 3. Connect via Bastion (Portal: VM → Connect → Bastion)
# az network bastion ssh --name brewbase-dev-bastion \
#   --resource-group brewbase-dev-network-rg \
#   --target-resource-id $(az vm show --name brewbase-dev-web-vm01 \
#     --resource-group brewbase-dev-app-rg --query id -o tsv) \
#   --auth-type password --username azureuser

# 4. Create a VMSS
az vmss create \
  --resource-group $RG \
  --name brewbase-dev-web-vmss \
  --image Ubuntu2204 \
  --vm-sku Standard_B2s \
  --instance-count 2 \
  --vnet-name brewbase-dev-vnet \
  --subnet app-subnet \
  --vnet-resource-group brewbase-dev-network-rg \
  --public-ip-address "" \
  --load-balancer brewbase-dev-lb \
  --backend-pool-name brewbase-web-pool \
  --orchestration-mode Flexible \
  --admin-username azureuser --generate-ssh-keys \
  --tags env=dev team=platform project=brewbase

# 5. Configure auto-scale
az monitor autoscale create \
  --resource-group $RG \
  --resource brewbase-dev-web-vmss \
  --resource-type Microsoft.Compute/virtualMachineScaleSets \
  --name brewbase-web-autoscale \
  --min-count 2 --max-count 5 --count 2

az monitor autoscale rule create \
  --resource-group $RG \
  --autoscale-name brewbase-web-autoscale \
  --condition "Percentage CPU > 70 avg 5m" \
  --scale out 1

az monitor autoscale rule create \
  --resource-group $RG \
  --autoscale-name brewbase-web-autoscale \
  --condition "Percentage CPU < 30 avg 10m" \
  --scale in 1
```

## 8. Hands-on lab

See [labs/LAB11_Brewbase_web_on_a_VM_and_then_a_scale_set/README.md](../labs/LAB11_Brewbase_web_on_a_VM_and_then_a_scale_set/README.md).

**Goal:** Deploy the Brewbase frontend on a `B2s` VM, connect via Bastion, then migrate it to a two-instance VMSS with auto-scale rules.

**Success criteria:**
- VM accessible via Bastion (no public IP)
- VMSS shows 2 healthy instances in the backend pool
- Auto-scale rule visible in `az monitor autoscale list`

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| AzureBastionSubnet too small | Bastion creation fails | Subnet must be `/27` or larger |
| VM deployed with public IP by default | Security risk | Add `--public-ip-address ""` to `az vm create` |
| Wrong orchestration mode for LB | VMSS cannot join Load Balancer backend pool | Use `Flexible` orchestration mode |
| Auto-scale scale-in too aggressive | VMs terminated mid-request | Add a scale-in cooldown: `--scale-in-cooldown 10m` |
| SSH key not saved | Cannot authenticate to Bastion | Use `--generate-ssh-keys` and note the key path |

## 10. Best practices

1. **Never assign public IPs to VMs** — use Bastion for management access; it eliminates brute-force SSH attempts entirely.
2. **Use managed disks, not unmanaged** — managed disks are HA, snapshotted atomically, and no longer require a storage account.
3. **Standard SSD for dev, Premium SSD for prod** — the latency difference matters for database workloads.
4. **VMSS Flexible orchestration for new workloads** — Flexible mode supports mixed instance types and zones.
5. **Tag auto-scale profiles with comments** — `az monitor autoscale show` output is sparse; a note in the profile name identifies the owner.

## 11. Knowledge check

1. Azure Bastion provides SSH/RDP access to VMs:
   a) Via a jump VM with a public IP  b) Without any public IP on the target VM  c) Via a VPN gateway  d) Only from within the same VNet

2. The minimum subnet size for `AzureBastionSubnet` is:
   a) `/29`  b) `/28`  c) `/27`  d) `/24`

3. VMSS Flexible orchestration mode (vs. Uniform):
   a) All VMs are identical  b) VMs can be mixed types and are individually managed  c) Only supports Linux  d) Does not support auto-scale

4. An auto-scale scale-out rule triggers when:
   a) The VMs are stopped  b) A configured metric exceeds the defined threshold  c) A new VM is added manually  d) The load balancer health probe fails

**Answers:** 1-b, 2-c, 3-b, 4-b

## 12. Practical assignment

1. Deallocate (not delete) the single `brewbase-dev-web-vm01` and start it again; observe the difference in private IP assignment between static and dynamic allocation.
2. Set the VMSS upgrade policy to `Rolling` with 25 % max batch size and health probe enabled, then trigger an image upgrade.
3. Stress-test the VMSS with `stress --cpu 4 --timeout 300` on one instance and observe whether auto-scale adds a third instance.

## 13. Lesson summary

Azure VMs are deployed without public IPs, with Bastion providing secure SSH/RDP access. VM sizes follow a family pattern; `B2s` suits dev, `D4s_v5` suits production. VMSS manages groups of identical VMs with auto-scale and rolling upgrade support. Flexible orchestration is the recommended mode for new deployments. The Brewbase dev environment now has a two-instance VMSS behind the Standard Load Balancer.

## 14. Further learning

- [Azure Virtual Machines documentation](https://learn.microsoft.com/en-us/azure/virtual-machines/)
- [Azure Bastion documentation](https://learn.microsoft.com/en-us/azure/bastion/)
- [VMSS documentation](https://learn.microsoft.com/en-us/azure/virtual-machine-scale-sets/)
- [Azure VM sizes](https://learn.microsoft.com/en-us/azure/virtual-machines/sizes/overview)
