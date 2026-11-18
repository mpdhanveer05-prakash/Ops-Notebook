# C13-L03 Resources, data sources, dependencies and meta-arguments: reference solution and marking notes

The reference for the lab part is `labs/LAB03_A_Network_Of_Brewbase_Containers/files/foreach/main.tf`. Authoring note: written without Terraform, OpenTofu or Docker available; not executed.

## Reference changes for the assignment

```hcl
locals {
  other_services = { for k, v in var.services : k => v if k != "db" }
}

resource "docker_container" "db" {
  name  = "c13-lab03-db"
  image = docker_image.svc["db"].image_id
  env   = local.db_env

  networks_advanced {
    name = docker_network.net.name
  }

  volumes {
    volume_name    = docker_volume.db.name
    container_path = "/var/lib/postgresql/data"
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "docker_container" "svc" {
  for_each = local.other_services
  name     = "c13-lab03-${each.key}"
  image    = docker_image.svc[each.key].image_id

  networks_advanced {
    name = docker_network.net.name
  }
}

check "orders_running" {
  assert {
    condition     = docker_container.svc["orders"].must_run
    error_message = "The orders container is not set to run."
  }
}
```

The `orders` port 8083 would be added back with a `dynamic "ports"` block for the `orders` key or a separate resource. `docker_image.svc` still uses `for_each = var.services` with the `:latest` precondition.

## Cleanup procedure (because of `prevent_destroy`)

`terraform destroy` fails with `Instance cannot be destroyed ... prevent_destroy`. Remove the `prevent_destroy` line in a reviewed change (or comment it out), apply, then destroy. The README must say this.

## Expected plans

| Change | Plan line |
|---|---|
| add `inventory` | `Plan: 2 to add, 0 to change, 0 to destroy.` |
| remove `cache` (for_each) | `Plan: 0 to add, 0 to change, 2 to destroy.` |
| remove middle name (count) | more than 2 destroys; containers at later indexes replaced (the exact number depends on the image objects) |

## Marking notes

| Criterion | Evidence |
|---|---|
| Correct `for_each` use | keyed map, `docker_image.svc[each.key]` references |
| Guard rail understood | `prevent_destroy` on the database with the documented removal steps; recognises it blocks replacement as well as destroy |
| Conditions | precondition failure message observed; check block present and tested |
| Plans read correctly | the three `Plan:` lines match the table or the learner explains differences |
| JSON plan usage | working `jq` command listing changed addresses |

Common errors: using `count` and being surprised by replacements; trying to make `prevent_destroy` conditional on `each.key` (not allowed in Terraform); forgetting that a moved database address looks like a rename and plans a destroy.
