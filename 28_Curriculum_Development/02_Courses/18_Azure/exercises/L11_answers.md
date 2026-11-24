---
lesson: C18-L11
type: answers
---

# L11 Answers — Virtual machines and scale sets

**Q1.** A developer created a VM with `az vm create` and noticed it has a public IP. What default behaviour caused this?

`az vm create` creates a public IP by default unless `--public-ip-address ""` is specified. Brewbase VMs must always use `--public-ip-address ""` and rely on Azure Bastion for management access.

**Q2.** Why must `AzureBastionSubnet` be at least `/27`?

Azure Bastion reserves IP addresses for its infrastructure within the subnet. A `/28` has 11 usable addresses; that is not enough for Bastion's internal components plus overhead. Microsoft requires `/27` (27 usable) as the minimum.

**Q3.** What is the difference between VMSS Flexible and Uniform orchestration modes?

Flexible orchestration treats each VM as an independent instance; mixed sizes, zones, and fault domains are supported. Uniform orchestration manages all VMs as identical copies of a single model; all instances are the same size. Flexible is recommended for new deployments because it supports more scenarios.

**Q4.** A VMSS auto-scale scale-in event terminates a VM while it is processing a request. How is this prevented?

Configure a scale-in cooldown period (`--scale-in-cooldown`) and use connection draining. With connection draining enabled, the load balancer stops sending new connections to the instance being terminated and waits for in-flight connections to complete before the instance is removed from the pool.
