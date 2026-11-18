# C13-L03 Resources, data sources, dependencies and meta-arguments: knowledge check answers

1. **b.** Instances of a `for_each` resource are addressed with the key in brackets and quotes. (c) is how a `count` instance would look; (a) is not valid; (d) is a data source.

2. **b.** A reference to another resource's attribute creates an implicit dependency. `depends_on` is explicit; block order is irrelevant; `count` is unrelated.

3. With `count`, instance `[1]` now describes `orders` (its name and image arguments change, which forces replacement) and instance `[2]` is destroyed. So the container at index 1 is replaced and the one at index 2 destroyed: two containers are destroyed (one is recreated) although only one service was removed. The matching image objects shift too. With `for_each` keyed by name, only the `["cache"]` instance disappears; `["db"]` and `["orders"]` keep their identity and are untouched.

4. When a dependency exists but no argument refers to the other resource, for example the LAB02 container that mounts a folder created by `local_file.index`. Overuse hides real relationships, can force needless replacements, slows plans and makes the code harder to read; a reference states the relationship and documents it.

5. `prevent_destroy = true` in the resource's `lifecycle` block. It makes any plan that would destroy (or replace) the resource fail with an error, so the replacement cannot be applied by accident. It does not stop someone from removing the argument and applying, does not protect against deletion outside the tool, and does not back the data up.

6. **b.** A `check` block can hold a scoped data source, and a failing assertion is reported as a warning; it does not abort the run. Preconditions and postconditions are the blocking tools.

7. A precondition is tested before the resource is planned or changed and protects an assumption, for example "the image tag for the web container is not `latest`". A postcondition is tested after the resource exists and verifies a promise about the result, for example "the container has at least one published port". Both stop the run with the `error_message` if false.

8. `for_each = toset(["a", "b", "b"])`. The set removes the duplicate, so two instances result (`["a"]` and `["b"]`). `each.key` and `each.value` are both the string.

9. (1) Make the dependency explicit by creating the network in a prior, separately applied configuration, and document the order; (2) have the configuration create the network itself (a resource) for local use, keeping the data source for environments where the platform team owns it, perhaps selected by a variable. For a shared platform network, keep the data source: the application stack must not create or own it, and a clear "not found" error is the correct behaviour when the platform layer is missing.

10. `-parallelism=N` (for example `terraform apply -parallelism=3`). The default is 10. Lowering it reduces the request rate but makes large applies slower because independent operations wait for a free slot.
