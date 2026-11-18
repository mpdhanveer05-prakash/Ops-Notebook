# C13-L08 Import, refactoring and drift: knowledge check answers

1. **b.** A `moved { from = ... to = ... }` block tells the tool the two addresses are the same object, so the state entry is renamed instead of being destroyed and created.

2. **b.** It removes the resource from management (the state entry is dropped) and, because `destroy = false`, the real network is kept. The resource block must have been deleted from the code.

3. The imported object does not match the resource block: the real volume has a different `driver` than the code states (or the provider default differs). Decide: adopt (change the code to the real value, if the real value is right) or revert (accept the update so apply changes the object, if the code is right and a change is safe). Do not apply blindly; check what the change does to the real object (a driver change may mean replacement).

4. ```hcl
   moved {
     from = docker_container.svc[0]
     to   = docker_container.svc["db"]
   }

   moved {
     from = docker_container.svc[1]
     to   = docker_container.svc["cache"]
   }
   ```
   The plan should then show two `has moved` lines and no destroy.

5. Revert makes reality match the code (apply undoes the manual change); adopt changes the code to match the manual change after review. `ignore_changes` is right when another system legitimately owns the attribute, for example an autoscaler that sets `desired_capacity`, so the tool should neither revert nor report it; name the owner in a comment.

6. Add `lifecycle { ignore_changes = [desired_capacity] }` (the autoscaler owns that value) so the nightly job stops alerting on expected behaviour. Do not apply nightly to "fix" it, do not silence the whole alert, and do not use `ignore_changes = all`.

7. Blocks are code: reviewed once, replayed automatically on each environment's next apply, and visible in the plan. The CLI command is imperative and per state: someone must remember to run it three times, in order, with nobody reviewing it.

8. 0 for no changes, 1 for an error, 2 for changes. Example:
   ```bash
   terraform plan -detailed-exitcode -input=false >/dev/null 2>&1
   case $? in
     0) echo "OK no drift" ;;
     2) echo "DRIFT changes present" ;;
     *) echo "ERROR plan failed" ;;
   esac
   ```

9. Any two of: the resource's arguments changed as well as its address (the plan shows `forces replacement` for another reason); the `from` address does not match what is in state (typo, wrong module path or key); the target address already existed in state; the environment being planned does not use the state you think (wrong backend or workspace).

10. It is a draft that lists every attribute the provider returned. Look for read-only or computed attributes that cannot be set, secrets or credentials embedded as literals, hard-coded values that should be variables or references, defaults that make the code noisy, and attributes that cause a replacement if applied.
