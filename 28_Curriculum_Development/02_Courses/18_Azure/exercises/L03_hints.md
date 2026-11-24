# C18-L03 Practical Assignment Hints

**Task 1 — Assign Owner to admins group:**
- Get the group object ID: `az ad group show --group "brewbase-admins" --query id -o tsv`
- Assign: `az role assignment create --assignee <id> --role "Owner" --scope "/subscriptions/<sub-id>"`

**Task 2 — Remove and recreate scoped assignment:**
- Remove: `az role assignment delete --assignee <group-id> --role "Contributor" --scope "/subscriptions/<sub-id>"`
- Recreate scoped to `app-rg` only

**Task 3 — Audit service principal assignments:**
- `az role assignment list --all --query "[?principalType=='ServicePrincipal'].{role:roleDefinitionName,principal:principalName,scope:scope}" -o table`
- Look for Owner at broad scopes as a red flag
