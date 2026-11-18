# C13-L02 First configuration with Terraform and OpenTofu: knowledge check answers

1. **c.** `~> 4.0` means at least 4.0 and below 5.0, so 4.7.3 and 4.9.0 qualify. (a) allows only one version. (b) `~> 4.7.0` allows 4.7.x only, so 4.9.0 fails. (d) excludes 4.9.0.

2. **c.** `-/+` is replacement (destroy, then create). `~` is an in-place update, `+` a create, `<=` a data-source read.

3. `.terraform/` is a cache of downloaded provider binaries (and modules) that `init` rebuilds; it is not committed. `.terraform.lock.hcl` records the chosen provider versions and checksums so everyone gets the same builds; it is committed.

4. The refresh step finds that the container no longer exists, so the plan proposes to create it: `Plan: 1 to add, 0 to change, 0 to destroy.` and with `-detailed-exitcode` the exit code is 2 (changes present). The image and file are unaffected.

5. `Plan: 3 to add, 0 to change, 0 to destroy.` The container's ID is assigned by Docker when the container is created; it cannot be known at plan time, so the plan prints `(known after apply)`. The `image` attribute is also unknown for the same reason when the image is also being created.

6. Reasons the file runs on both: the core language and workflow are shared, and providers speak the same plugin protocol and are available from both registries. Reason for separate directories: each tool writes its own `.terraform/` and its own lock-file entries (registry.terraform.io versus registry.opentofu.org), so sharing a directory can make the second tool rewrite or reject what the first wrote.

7. ```hcl
   local = {
     source  = "hashicorp/local"
     version = "~> 2.5"
   }
   ```
   If you widen the constraint without running `init -upgrade`, the lock file keeps the previously selected version (the `constraints` line is updated, the `version` is not) because `init` prefers the locked version when it still satisfies the new constraint. A newer provider is installed only after `init -upgrade`.

8. `validate` checks syntax and internal consistency only; it does not contact Docker, so it cannot know a host port is taken. Next checks: `docker ps` (or `ss -ltnp | grep :8082`) to see what holds the port, and whether an earlier container from a previous apply is still running; then free the port or change `host_port`.

9. In a disposable lab or in a pipeline stage that applies a plan file that a human already reviewed. For shared environments a pipeline should save the plan (`plan -out`), publish it for review, and apply that saved plan after approval, rather than letting a new plan be computed and applied unseen.

10. `terraform plan -out=tfplan` then `terraform apply tfplan` (same with `tofu`). Applying a saved plan runs exactly those actions without a prompt; if the state changed in the meantime the tool refuses a stale plan ("Saved plan is stale"), and you must plan again. If only the real world changed (not the state), apply may fail or behave differently, so plans should be applied soon after being made.
