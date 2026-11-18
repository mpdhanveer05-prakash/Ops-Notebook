# C13-L08 Import, refactoring and drift: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: reading the broken plan</summary>

Pair each `will be destroyed` with any `will be created` of the same type: the container appears twice (old and new address). The legacy network is destroyed only because its block is gone. The manual change on the container is hidden until the address problem is fixed.
</details>

<details>
<summary>Hint 2: fix addresses first</summary>

Add the `moved` block from `docker_container.app` to `docker_container.web` and plan again. Now the real differences are visible: an in-place update of the restart policy and the legacy network.
</details>

<details>
<summary>Hint 3: the legacy network</summary>

A `removed` block replaces the resource block (which must stay deleted). Use `lifecycle { destroy = false }`. The plan should say the network is no longer managed and not destroyed.
</details>

<details>
<summary>Hint 4: the volume</summary>

`import { to = docker_volume.cache  id = "c13-lab08-cache" }` plus `resource "docker_volume" "cache" { name = "c13-lab08-cache" }`. Or delete the resource block, run `plan -generate-config-out=generated.tf`, and clean the output.
</details>

<details>
<summary>Hint 5: the restart policy and the drift script</summary>

To revert, write `restart = "no"` in the container block and apply. To prove drift detection, run `docker update --restart=always c13-lab08-web` and run the drift script: it must print DRIFT and exit 2. Make the configuration invalid (a typo) to see exit 1.
</details>
