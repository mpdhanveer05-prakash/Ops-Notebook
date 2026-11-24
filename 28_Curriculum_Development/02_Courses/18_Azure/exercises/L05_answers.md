# C18-L05 Knowledge Check Answers

1. **b) Add a custom role with that specific action** — The pipeline needs `Microsoft.Authorization/roleAssignments/write` added to a scoped custom role; upgrading to Owner is too broad.
2. **b) An Azure Policy Deny effect blocked the request** — `RequestDisallowedByPolicy` is the RBAC/Policy error code for a Deny effect.
3. **b) `az role assignment list --assignee <id>`** — This shows all role assignments for a specific principal.
4. **b) Cannot be deleted, but resources inside can be modified** — CanNotDelete blocks deletion; modifications are still allowed.
