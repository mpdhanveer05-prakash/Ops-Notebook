# C18-L01 Practical Assignment Hints

**Task 1 — Fourth resource group:**
- Use `az group create --name brewbase-dev-shared-rg --location eastus --tags env=dev team=platform project=brewbase`
- Verify with `az group show --name brewbase-dev-shared-rg`

**Task 2 — Budget with two alerts:**
- The `az consumption budget create` command accepts multiple `--notification-*` flags per threshold
- Alternatively, use the Portal: Cost Management → Budgets → Edit → Add alert condition

**Task 3 — Filter by tag:**
- `az group list --query "[?tags.project=='brewbase'].{name:name,tags:tags}" -o table`
- Tags are accessed as dictionary keys in JMESPath queries
