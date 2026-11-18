# C13-L05 Diagnosing failed plans and applies: knowledge check answers

1. **a.** A cycle error starts `Error: Cycle:` and lists the addresses. (b) is an unknown-count error, (c) a provider installation error, (d) an error from applying a stale saved plan.

2. **b.** `random_id.s.hex` exists only after apply, so the keys, and therefore the number of instances, cannot be known when the plan is built. `toset`, `hex` and string sets are all fine.

3. `init` fails with "no available releases match the given constraints" for `hashicorp/aws`, listing `< 4.0` and `~> 5.0`. Ways forward: (1) update or replace the vendored module with a version that supports provider 5.x; (2) relax the module's constraint and test that it works with 5.x; (3) pin the root to 3.x (not recommended: it blocks the upgrade the team wants). Prefer (1) or (2): the old module is the outlier, and the root owns the lock file.

4. `h1:` hashes cover the contents of one platform's provider package; `zh:` hashes cover the published zip archives. A lock file made on macOS has the `h1:` for `darwin_arm64` and the archive hashes; a Linux runner downloads the Linux package and may find no matching `h1:`, which can end in a checksum-mismatch error. Fix with `terraform providers lock -platform=linux_amd64 -platform=darwin_arm64 -platform=windows_amd64` (or `tofu providers lock ...`) and commit the lock file.

5. State contains the network (created successfully); nothing for the failed VM and nothing for resources that depend on it. The next plan shows only the VM (and its dependants) to be added. Deleting state would make the tool forget the network, so the next apply would try to create it again (a conflict or a duplicate), and you would lose the mapping to real objects.

6. `TF_LOG_PROVIDER=DEBUG TF_LOG_PATH=./apply.log terraform apply`. Search for `ERROR` and for HTTP status codes (`status`, `4xx`/`5xx`), and look at the last request and response before the failure; also check whether any request was made at all.

7. **a.** A create-time provisioner failed, so the resource was created but marked tainted. Deleting by hand shows as a create, a stale lock file affects `init`, and a type error stops earlier.

8. No: configuration errors fail the same way every run; an intermittent 429 is the platform throttling a burst of calls. First lower `-parallelism` (for example to 5), then, if needed, the provider's retry settings. Keep the code unchanged.

9. Reasons: it bypasses the graph, so changes elsewhere are skipped and state and code drift; it makes the pipeline apply something other than what was reviewed. Emergency use: repairing one broken object, or getting past an unknown-at-plan error once, followed immediately by a full plan and apply.

10. `terraform apply -replace='docker_container.svc["db"]'` (quote the address). It shows the replacement in the plan before anything changes and does not edit state in advance, whereas `terraform taint` modifies state at once and is deprecated.
