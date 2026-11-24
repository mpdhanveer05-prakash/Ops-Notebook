# C18-L07 Practical Assignment Hints

**Task 1 — Route table with default route:**
- `az network route-table create --resource-group brewbase-dev-network-rg --name app-subnet-rt --location eastus`
- `az network route-table route create --resource-group ... --route-table-name app-subnet-rt --name DefaultToNVA --address-prefix 0.0.0.0/0 --next-hop-type VirtualAppliance --next-hop-ip-address 10.0.1.4`
- Associate: `az network vnet subnet update ... --route-table app-subnet-rt`

**Task 2 — Staging spoke:**
- Create a new VNet with `10.11.0.0/16` and peer to hub (both directions)
- Verify dev cannot reach staging: no peering between them, only via hub

**Task 3 — next-hop:**
- `az network watcher show-next-hop --resource-group <vm-rg> --vm <vm-name> --source-ip 10.10.2.4 --dest-ip 8.8.8.8`
- After UDR: next hop should be `10.0.1.4` (VirtualAppliance), not `Internet`
