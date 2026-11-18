# C13-L06 Understanding and managing state: knowledge check answers

1. **b.** The serial increases with every change to the state; together with the lineage it protects against overwriting newer or foreign state.

2. **c.** To the tool they are different addresses: the old address has state but no code (destroy), the new one has code but no state (create). Use `state mv` or a `moved` block to tell it they are the same object.

3. It compares the configuration (desired), the state (last known) and the refreshed real infrastructure. With no state the tool has no record of owning anything, so every resource in code looks new and is planned for creation, even if the object already exists; the apply then fails with conflicts or creates duplicates.

4. `state rm` only removes the tracking entry; the database keeps running and keeps costing money. The next plan proposes to create a new database from the code (it no longer knows the old one exists), and may fail on a name clash. To really remove it, destroy it through the tool (or adopt it back with import and then destroy).

5. `terraform state mv docker_container.db module.stack.docker_container.db` then `terraform plan` (it must say `No changes`). The declarative alternative is a `moved` block: `moved { from = docker_container.db  to = module.stack.docker_container.db }`, which is reviewed in the pull request and works for every environment.

6. State stores all attributes in plain text; `sensitive` only hides values in plan, apply and output display. Controls (any three): keep state out of Git and use `.gitignore`/pre-commit rules; use an access-controlled, encrypted, versioned remote backend; restrict read access; avoid secrets in configuration (generate in the platform, secret manager, ephemeral values/write-only arguments where supported); use OpenTofu state encryption; rotate the exposed secret.

7. A normal plan refreshes and then proposes infrastructure changes to match the code. A refresh-only plan refreshes and shows only how the state would be updated to match reality, proposing no infrastructure changes. Choose it to see and record drift without reverting it, or to accept a known manual change into state before deciding what to do about the code.

8. **b.** OpenTofu encrypts client-side before storing, with keys from a key provider. Terraform does not have it, it does not replace access control, and it is built in rather than a registry plugin.

9. `terraform apply -replace=docker_volume.data` (or `plan -replace=...` to preview). `terraform taint` is deprecated in its favour because it edits state ahead of the plan and its effect is not visible in review.

10. The pushed file was older than the real state, so the tool believed yesterday's resources were not there. Before pushing, compare `serial` and `lineage` of the file and the current state (`terraform state pull | jq '.serial, .lineage'`), keep a backup of the current state, and prefer restoring from the backend's versions with a plan check afterwards.
