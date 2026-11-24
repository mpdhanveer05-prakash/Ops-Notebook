# C18-L05 Practical Assignment Hints

**Task 1 — Low-privilege user test:**
- Create a test user: `az ad user create --display-name "Test Reader" --user-principal-name testread@<domain> --password "TestPass1!"`
- Assign Reader on `app-rg`: `az role assignment create --assignee <user-id> --role "Reader" --scope "/subscriptions/<sub-id>/resourceGroups/brewbase-dev-app-rg"`
- Test operations: `az group delete`, `az storage account create`, `az group show`, `az resource list`

**Task 2 — Audit HTTPS-only policy:**
- Use built-in policy: `az policy definition list --query "[?contains(displayName,'HTTPS')].{name:name,id:id}" -o table`
- Assign with `--enforcement-mode DoNotEnforce` for audit-only mode

**Task 3 — Lock removal script:**
- Use Bash error handling: `trap 're-add-lock' EXIT` or explicit `if/then`
- Key: re-add the lock in both success and failure paths
