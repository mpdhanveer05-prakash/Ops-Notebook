# C18-L06 Practical Assignment Hints

**Task 1 — Application security groups:**
- Create: `az network asg create --resource-group brewbase-dev-network-rg --name asg-app --location eastus`
- When creating NSG rules with ASG source: `--source-asgs asg-app` instead of `--source-address-prefixes`
- ASGs must be in the same VNet region as the NSG

**Task 2 — Flow Logs:**
- Flow Logs require a storage account and Network Watcher enabled in the region
- `az network watcher flow-log create --resource-group NetworkWatcherRG --nsg brewbase-dev-network-rg/data-nsg --storage-account <id> --retention 7`
- Network Watcher is auto-created when you create the first VNet in a region

**Task 3 — ip-flow test:**
- `az network watcher test-ip-flow --resource-group <vm-rg> --vm <vm-name> --direction Inbound --protocol TCP --local <vm-ip>:5432 --remote <source-ip>:1234`
- Requires Network Watcher to be enabled
