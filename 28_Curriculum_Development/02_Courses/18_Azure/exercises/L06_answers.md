# C18-L06 Knowledge Check Answers

1. **b) AzureBastionSubnet** — Azure Bastion requires this exact subnet name.
2. **c) By priority number, lowest first** — NSG rules are evaluated from lowest priority number (highest priority) upward.
3. **b) The managed IP ranges for Azure SQL in East US** — Service tags resolve to Microsoft-managed IP ranges.
4. **b) Traffic is denied (subnet denies it before the NIC)** — Inbound traffic hits the subnet NSG before the NIC NSG; a subnet deny blocks it.
