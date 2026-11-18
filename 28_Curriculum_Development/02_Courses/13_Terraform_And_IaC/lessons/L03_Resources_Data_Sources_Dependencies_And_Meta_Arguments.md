---
id: C13-L03
course: C13
module: C13-M2
title: Resources, data sources, dependencies and meta-arguments
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C13-L02]
environment: local-containers
cost: "Free. Docker Engine and public images (postgres, valkey, nginx); no accounts."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Docker Engine", "Terraform 1.16.7 or OpenTofu 1.12.12", "provider kreuzwerker/docker ~> 4.0", "jq"]
diagrams: [C13-D03]
labs: [C13-LAB03]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Resources, data sources, dependencies and meta-arguments

## 1. Lesson introduction

One container is easy. Brewbase on a developer's machine is three: PostgreSQL, a Valkey cache and the `orders-api`, plus a network that joins them and a volume that keeps the database files. The containers must not start before the network exists, the API image must be pulled before the API container runs, and the team wants to be able to add a fourth service by adding four lines, not forty.

This lesson is about how a configuration says all that. You learn how one resource refers to another (and how those references quietly build a **dependency graph** that decides the order of work), how to create many similar objects with `count` and `for_each`, and why the choice between them decides whether removing one service from a list is a small change or a cascade of replacements. You also learn the controls for the awkward cases: replace this before that is destroyed, never destroy this, ignore changes made elsewhere, and stop early with a clear message when an assumption is false.

**The problem this lesson solves:** creating several related resources in the right order, safely, from one description, without surprises when the list of things changes.

## 2. Prerequisites

- [C13-L02](L02_First_Configuration_With_Terraform_And_OpenTofu.md): the workflow, plan symbols, providers and the lock file.
- You can read a Docker run command and know what a network and a volume are ([C12-L11](../../12_Docker/lessons/L11_Container_Networking_Port_Publishing_And_Service_Discovery.md), [C12-L12](../../12_Docker/lessons/L12_Volumes_Bind_Mounts_And_Tmpfs_Keeping_Data_And_Configuration.md)).

**Self-check:**

1. In `docker_image.web.image_id`, which part is the resource type, which the local name, and which the attribute? (`docker_image` is the type, `web` the local name, `image_id` the attribute.)
2. What does `(known after apply)` mean in a plan? (The value will only exist once the real object is created.)
3. What does `-/+` mean in a plan? (Destroy then create: a replacement.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Reference resources and data sources by address and explain how references build the dependency graph.
2. Create many similar resources with `count` and `for_each` and explain why `for_each` keys are safer than indexes.
3. Control replacement and protection with `lifecycle` arguments: `create_before_destroy`, `prevent_destroy`, `ignore_changes` and `replace_triggered_by`.
4. Add preconditions, postconditions and `check` blocks that fail early with a clear message.

## 4. Conceptual explanation

### 4.1 Resources and their addresses

A **resource** block declares one infrastructure object (or, with meta-arguments, several). Its **address** is how the tool and you refer to it:

| Address | Refers to |
|---|---|
| `docker_container.web` | the single container declared with that type and name |
| `docker_container.web[0]` | the first instance of a resource created with `count` |
| `docker_container.svc["db"]` | the instance with key `"db"` of a resource created with `for_each` |
| `module.stack.docker_container.web` | the same resource inside a child module called `stack` |
| `data.docker_network.bridge` | a data source (always starts with `data.`) |

Addresses appear in plans, in state commands and in error messages, so learn to read them. A **resource** has **arguments** you set and **attributes** you read. After creation, attributes include values chosen by the platform, such as an ID.

### 4.2 Data sources

A **data source** reads an existing object instead of creating one. It is declared with `data` and read, never changed:

```hcl
data "docker_network" "bridge" {
  name = "bridge"
}
```

Use a data source for something another team or tool owns, such as a shared network, an existing image or the current account ID. Reference it as `data.docker_network.bridge.id`.

**Timing matters.** If all the arguments of a data source are known at plan time, it is read during planning and its values are used right away. If an argument depends on something not yet created, the read is deferred to apply, and everything that uses its results shows `(known after apply)`. In a plan a data read is marked `<=`.

### 4.3 Dependencies from references

Terraform and OpenTofu do not run your file from top to bottom. They build a **dependency graph**: a node per resource, and an edge from A to B if A uses something from B. A **reference** such as `docker_image.web.image_id` inside `docker_container.web` creates the edge **container -> image**. This is an **implicit dependency**. The tool then creates the image first and destroys it last, and runs independent branches **in parallel** (by default up to 10 operations at once; `-parallelism=N` changes that).

An **explicit dependency** is written with `depends_on = [ ... ]`. Use it only when there is a real dependency the tool cannot see, because no argument refers to the other resource. The LAB02 container needed `depends_on = [local_file.index]` because the file creates a folder that the container mounts, but no argument of the container mentions the file. Over-using `depends_on` slows plans and hides intent; prefer a reference when one exists.

You can print the graph: `terraform graph` writes it in DOT format, which graphviz turns into a picture. In the Brewbase stack the network, the volume and the image objects have no edges among them, so they are created at the same time.

### 4.4 `count` and `for_each`

Both meta-arguments create several instances from one block.

**`count`** takes a whole number. Instances are numbered `0, 1, 2...` and you read the number as `count.index`. It is natural for "N identical things", or an on/off switch (`count = var.enabled ? 1 : 0`).

**`for_each`** takes a **map** or a **set of strings**. Each element makes one instance, identified by its **key**; inside the block `each.key` and `each.value` give the key and the value. A list must first be turned into a set with `toset()`.

```hcl
variable "services" {
  type = map(string)
  default = {
    db     = "postgres:17-alpine"
    cache  = "valkey/valkey:8-alpine"
    orders = "nginx:1.27-alpine"
  }
}

resource "docker_image" "svc" {
  for_each = var.services
  name     = each.value
}
```

### 4.5 Why `for_each` keys are safer than indexes

With `count`, the identity of an instance is its position. Imagine `names = ["db", "cache", "orders"]`. The instances are `[0]` db, `[1]` cache, `[2]` orders. Remove `"cache"` from the middle: the list is now `["db", "orders"]`. Instance `[1]` is still there, but it now describes *orders*, so its name and image arguments change (a replacement, since a container's name cannot change in place), and `[2]` no longer exists and is destroyed. One removed service becomes two destroyed containers and one new one. In a real system "orders" might hold data.

With `for_each`, the identity is the key. Instances are `["db"]`, `["cache"]`, `["orders"]`. Remove `cache` and exactly `["cache"]` disappears; the others are untouched. That is the **index-shift problem**, and it is why keyed `for_each` is the default choice for collections that can change. Use `count` for "how many identical copies" and the 0-or-1 switch.

Two rules limit `for_each`. The keys must be **known at plan time**: a key that comes from an attribute only known after apply (such as a generated ID) produces an error like `The "for_each" map includes keys derived from resource attributes that cannot be determined until apply` (C13-L05 teaches the fix). And values marked sensitive cannot be used as the collection.

### 4.6 The `lifecycle` block

A `lifecycle` block changes how the tool treats one resource over time.

| Argument | Effect | Typical use |
|---|---|---|
| `create_before_destroy = true` | When a replacement is needed, create the new object first, then destroy the old | Anything with a name or address that clients depend on |
| `prevent_destroy = true` | Any plan that would destroy this resource fails with an error | Databases, state buckets, DNS zones |
| `ignore_changes = [attr, ...]` | Differences in the named attributes are ignored | An attribute that something else manages, such as a tag set by a cost tool |
| `replace_triggered_by = [ref, ...]` | Replace this resource when the referenced resource (or attribute) changes | Restart a container when its config file is replaced |

`prevent_destroy` is a guard rail for plans, not a security control: someone can remove the argument and apply. It also blocks `terraform destroy`, so a lab that uses it needs the argument removed before cleanup. The arguments of `lifecycle` mostly must be literal values; OpenTofu relaxed this for `prevent_destroy` in recent versions so it can use a variable, which is an example of a difference between the tools (check the documentation for your version).

### 4.7 Conditions: preconditions, postconditions and `check`

A **precondition** is an assertion inside a resource's `lifecycle` block, tested *before* the resource is planned or changed. A **postcondition** is tested *after*, against the result. If the condition is false, the run stops with your `error_message`:

```hcl
resource "docker_image" "svc" {
  for_each = var.services
  name     = each.value

  lifecycle {
    precondition {
      condition     = !endswith(each.value, ":latest")
      error_message = "Pin the image tag: ':latest' is not reproducible."
    }
  }
}
```

A **`check` block** is a looser tool: it holds assertions about the *whole system* and reports failures as **warnings** that do not stop the run. A check can contain its own **scoped data source**, which exists only for that check, so it can ask the real world a question after apply:

```hcl
check "web_is_up" {
  data "http" "web" {
    url = "http://localhost:8082"
  }

  assert {
    condition     = data.http.web.status_code == 200
    error_message = "The web container did not answer with HTTP 200."
  }
}
```

(The `http` data source comes from the `hashicorp/http` provider, which would also need to be listed in `required_providers`.) Use a precondition to protect an assumption a resource makes, a postcondition to verify what a resource promised, and a check to monitor the health of the whole.

### 4.8 Provisioners and `terraform_data`

A **provisioner** runs a command during create or destroy (`local-exec` runs it on your machine, `remote-exec` over SSH). The documentation calls them a last resort: they are outside the plan, their effects are not recorded in state, and they fail in ways the tool cannot repair. Prefer a provider resource, a cloud-init script, an image or a configuration management tool.

When you need a place to hang a trigger or a one-off action, use the built-in **`terraform_data`** resource. It needs no provider, stores `input` and exposes it as `output`, and its `triggers_replace` argument replaces it when a value changes. It replaces the older `null_resource` from the `null` provider; both tools support `terraform_data`.

### 4.9 Parallelism

By default the tool performs up to **10** resource operations at once, limited by the graph (a node waits for its dependencies). `-parallelism=N` on `plan` and `apply` changes the limit. Lower it if an API rate-limits you; raise it rarely.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Address | The name used for a resource instance, such as `docker_container.svc["db"]` | The platform's ID |
| Data source | Read-only lookup of an existing object | A resource |
| Implicit dependency | Created by a reference between resources | `depends_on` |
| Dependency graph | Directed graph of resources that decides order and parallelism | The order of blocks in the file |
| `count` / `for_each` | Meta-arguments that create several instances | Loops in a programming language |
| Index-shift | Instances renumbered when a list changes | A bug |
| Lifecycle | Per-resource rules for replace, protect and ignore | Provider arguments |
| Precondition / postcondition | Assertions before / after a resource | `check` blocks (whole-system, warning only) |
| `terraform_data` | Built-in resource for triggers and values | `null_resource` |

## 5. Architecture and working principles

```mermaid
%% C13-D03 Dependency graph built from references
flowchart TD
    net["docker_network.net"]
    vol["docker_volume.db"]
    imgdb["docker_image.svc[db]"]
    imgcache["docker_image.svc[cache]"]
    imgorders["docker_image.svc[orders]"]
    cdb["docker_container.svc[db]"]
    ccache["docker_container.svc[cache]"]
    corders["docker_container.svc[orders]"]
    out["output container_names"]
    cdb -->|"image_id"| imgdb
    cdb -->|"name"| net
    cdb -->|"volume_name"| vol
    ccache -->|"image_id"| imgcache
    ccache -->|"name"| net
    corders -->|"image_id"| imgorders
    corders -->|"name"| net
    out --> cdb
    out --> ccache
    out --> corders
```

*Figure 3. The graph the tool derives from the Brewbase stack. An arrow means "uses a value from". Nodes with no arrow between them run in parallel.*

1. The tool reads every reference such as `docker_image.svc[each.key].image_id` and draws an edge from the container to the image.
2. Nodes without incoming dependencies (the network, the volume and the three images) are created first, at the same time (up to the parallelism limit).
3. Each container is created as soon as everything it uses exists.
4. The output waits for all containers.
5. On destroy the order is reversed: outputs and containers go first, then the images, the network and the volume.

**Alt text:** A top-down graph with the network, volume and three image resources at the bottom, three containers above them each pointing to what they use, and an output at the top pointing to all containers.

### 5.1 The plan walks the graph twice

The tool walks the graph in dependency order to compute the plan, then walks it again to apply. During planning it knows the values you wrote and the values of anything that already exists; it marks the rest `(known after apply)`. That is why `for_each` keys and `count` values must be known at plan time: the tool must know *how many* instances exist before it can draw the graph.

### 5.2 Where state fits in

Each instance in the graph corresponds to one entry in state, keyed by its full address. The key `["cache"]` in the address is what lets the tool match the configuration to the object it created earlier. With `count` the matching key is the index, which is the root of the index-shift problem. Lesson C13-L06 returns to this.

### 5.3 How replacement works with `create_before_destroy`

By default a replacement destroys the old object and then creates the new one (`-/+`). With `create_before_destroy = true` the order flips (`+/-`): the new object is created while the old one still exists, and the old one is destroyed afterwards. That avoids downtime for things like DNS records or load balancers. It requires that both objects can exist at once, so a fixed name (like a container name) will collide; give the object a generated or changing name, or use a different approach. Dependencies inherit the setting: if A needs `create_before_destroy`, anything A depends on is also created first.

## 6. Real-world engineering examples

**Example 1: the removed service that took its neighbour with it.** A team defines five worker containers as a list and uses `count`. They retire the second worker by deleting its entry. The plan shows replacements for workers three to five too, because their indexes shifted. The review catches it because the plan summary says `4 to add, 0 to change, 4 to destroy` for a one-line change. They switch to `for_each` over a map keyed by worker name, and the same removal becomes `0 to add, 0 to change, 2 to destroy` (the container and its image object).

**Example 2: the database nobody may delete.** The platform team puts `prevent_destroy = true` on the Brewbase production database. Months later a refactor accidentally renames the resource, which the plan reads as destroy-and-create. The plan fails with an error naming the resource instead of deleting a database. The engineer then uses a `moved` block (C13-L08) and the plan is clean. The guard rail turned a data-loss incident into a failed pipeline.

**Example 3: a platform-owned network.** The platform team owns the shared network; application teams must not recreate it. Each application configuration reads it with a data source and attaches its containers to it. If the network is renamed, the application plan fails at the data source with a clear "not found" message rather than quietly creating a second network. (Illustrative scenario.)

## 7. Technical demonstration

The full lab files are in LAB03. These steps show the core effects in a small configuration, using Ubuntu 24.04 and Docker. Create `~/c13-demo03/count/main.tf` with the LAB03 count version and `~/c13-demo03/foreach/main.tf` with the `for_each` version, or copy both from the lab folder.

### 7.1 Apply the `for_each` version and read addresses

```bash
cd ~/c13-demo03/foreach && terraform init && terraform apply -auto-approve
terraform state list
```

```text
docker_image.svc["cache"]
docker_image.svc["db"]
docker_image.svc["orders"]
docker_container.svc["cache"]
docker_container.svc["db"]
docker_container.svc["orders"]
docker_network.net
docker_volume.db
```

(Order may differ.) `state list` prints one address per instance; the bracketed keys come from the map. (`-auto-approve` is acceptable here because the stack is throwaway.)

### 7.2 Show the graph

```bash
terraform graph | head -25
```

```text
digraph G {
  rankdir = "RL";
  node [shape = rect, fontname = "sans-serif"];
  "docker_container.svc" [label="docker_container.svc"];
  ...
  "docker_container.svc" -> "docker_image.svc";
  "docker_container.svc" -> "docker_network.net";
```

(Exact lines vary by version; the shape is a DOT directed graph with edges from dependants to dependencies.) With graphviz installed, `terraform graph | dot -Tsvg > graph.svg` draws it. The graph groups instances under their resource block.

### 7.3 Remove the middle service with `for_each`

Create `without_cache.tfvars` with the `services` map minus `cache` and plan:

```bash
terraform plan -var-file=without_cache.tfvars
```

```text
  # docker_container.svc["cache"] will be destroyed
  # (because key ["cache"] is not in for_each map)
  - resource "docker_container" "svc" { ... }

  # docker_image.svc["cache"] will be destroyed
  # (because key ["cache"] is not in for_each map)
  ...
Plan: 0 to add, 0 to change, 2 to destroy.
```

The comment `(because key ["cache"] is not in for_each map)` is the tool telling you exactly why. The other instances do not appear because they are unchanged.

### 7.4 The same removal with `count`

```bash
cd ../count && terraform init && terraform apply -auto-approve
terraform plan -var-file=without_cache.tfvars
```

```text
  # docker_container.svc[1] must be replaced
-/+ resource "docker_container" "svc" {
      ~ image = ... # forces replacement
      ~ name  = "c13-lab03-c-cache" -> "c13-lab03-c-orders" # forces replacement
  ...
  # docker_container.svc[2] will be destroyed
  # (because index [2] is out of range for count)
Plan: 2 to add, 0 to change, 4 to destroy.
```

The numbers depend on how many image objects change as well, but the shape is fixed: an instance that you did not touch is replaced, and the last index is destroyed. Destroy both stacks with `terraform destroy -auto-approve` in each folder.

### 7.5 A precondition in action

```bash
terraform plan -var 'services={db="postgres:latest"}'
```

```text
Error: Resource precondition failed

  on main.tf line 62, in resource "docker_image" "svc":
  62:       condition     = !endswith(each.value, ":latest")
    each.value is "postgres:latest"

Pin the image tag: ':latest' is not reproducible.
```

The message names the resource, the condition and your explanation. The plan stops before anything changes. (Line numbers in your run will differ.)

### 7.6 A `terraform_data` trigger

```hcl
resource "terraform_data" "config_version" {
  triggers_replace = [var.services["orders"]]
}
```

and in the container: `lifecycle { replace_triggered_by = [terraform_data.config_version] }`. Changing the image of `orders` replaces the trigger resource, which in turn replaces the container even if the container's own arguments looked unchanged. This pattern restarts a container when something outside its own arguments changes.

## 8. Hands-on lab

**Lab C13-LAB03: A network of Brewbase containers.** The lab starts with the `count` version given and asks you to write the `for_each` version, then compares the removal plans. Full instructions and the `check.sh` validator are in [`labs/LAB03_A_Network_Of_Brewbase_Containers/`](../labs/LAB03_A_Network_Of_Brewbase_Containers/README.md).

- **Objective:** declare the network, volume and three containers with `for_each`, render the graph, prove that `for_each` changes only the removed service while `count` shifts indexes.
- **Environment and cost:** local Docker and public images; free.
- **Tools:** Terraform 1.16.7 or OpenTofu 1.12.12, provider `kreuzwerker/docker ~> 4.0`, `jq`.
- **Validation:** `bash check.sh` counts the container deletions in each plan with `show -json`.
- **Cleanup:** `bash cleanup.sh`; verify with `docker ps -a --filter name=c13-lab03-`.

## 9. Common mistakes and troubleshooting

- **Using `count` for a list that changes.** The index-shift problem. If entries can be added or removed in the middle, use `for_each` with stable keys.
- **Keys that are not known at plan time.** `for_each = toset(random_id.x.hex)` or keys built from a resource ID fail with "cannot be determined until apply". Keys must come from variables, literals, or values known at plan time. (Next lesson, section on `for_each` errors.)
- **Passing a list to `for_each`.** `for_each` accepts a map or a set of strings. Use `toset(var.names)`; remember that sets are unordered and duplicates collapse.
- **Over-using `depends_on`.** It hides the real relationship and can force replacements and slow plans. First ask whether an argument can reference the other resource instead.
- **A missing dependency that works "by luck".** Two resources with no reference between them run in parallel; they may succeed on a fast machine and fail on a slow one. If one needs the other, make it explicit.
- **`prevent_destroy` surprises.** It stops `terraform destroy` and any replacement, including lab cleanup. Remove it (in a reviewed change) before intentionally destroying.
- **`ignore_changes = all` as a habit.** It silences the tool for everything on that resource. List only the attributes managed elsewhere.
- **Provisioners for configuration.** A `local-exec` that installs packages is invisible to the plan and not repeatable. Use images, cloud-init or configuration management.
- **Treating `check` as a gate.** A failed `check` warns; it does not stop the apply. Use preconditions and postconditions for conditions that must block.

**Debugging procedure for "wrong order" or "wrong replacement".** (1) Run `terraform graph` or read the plan's `# (because ...)` comments; the tool states why each change happens. (2) Find the address of the resource and open its block. (3) For wrong order, look for a missing reference or a stray `depends_on`. (4) For an unexpected replacement, find the line with `# forces replacement` and decide whether the argument must really change. (5) For `count` replacements, check whether a list changed at an earlier index.

## 10. Best practices

- **Default to `for_each` over maps for collections** and give keys meaning (`db`, `cache`, `orders`), not numbers.
- **Prefer references to `depends_on`.** Use `depends_on` only for hidden side-effect dependencies, with a comment saying what the hidden dependency is.
- **Put guard rails on the irreplaceable:** `prevent_destroy` on databases and state storage, `create_before_destroy` for things clients address by name, `ignore_changes` narrowly for attributes another system owns.
- **Read the `(because ...)` comments in plans.** They are cheap documentation.
- **Validate assumptions early** with preconditions (inputs, image tags, naming rules) and verify results with postconditions; use `check` blocks for health monitoring that should warn.
- **Treat provisioners as a smell.** If you need one, write down why in a comment.
- **Keep the graph shallow and the blocks small.** A long chain of dependencies means slower apply and harder reading.
- **Do not hand-edit instance counts in state to avoid a replacement.** Use `moved` blocks (C13-L08).

## 11. Knowledge check

Answers and explanations are in [`exercises/L03_answers.md`](../exercises/L03_answers.md).

1. (Multiple choice) What is the address of the instance with key `"cache"` of `docker_container.svc` created with `for_each`? a) `docker_container.svc.cache`; b) `docker_container.svc["cache"]`; c) `docker_container.svc[1]`; d) `data.docker_container.svc["cache"]`.
2. (Multiple choice) What creates an *implicit* dependency? a) `depends_on`; b) A reference to another resource's attribute; c) The order of blocks in the file; d) Using `count`.
3. (Prediction) `names = ["db", "cache", "orders"]` with `count`, one container per name named from the list. You remove `"cache"`. How many containers are destroyed or replaced, and why? Compare with `for_each` keyed by name.
4. (Conceptual) When is `depends_on` the right tool? Give an example from Brewbase and say what could go wrong if you used it everywhere.
5. (Scenario) A plan to change a Brewbase database's `name` argument shows `-/+` and `# forces replacement`. The database holds production data. Name the lifecycle argument that would have blocked this plan and explain what it does and does not protect against.
6. (Multiple choice) Which statement about `check` blocks is correct? a) A failed check aborts the apply; b) A check can contain a scoped data source and failures are reported as warnings; c) Checks run only during destroy; d) Checks replace preconditions.
7. (Conceptual) Explain the difference between a precondition and a postcondition, with one example of each for the Brewbase web container.
8. (Practical) Write the `for_each` expression that creates one `docker_container` per element of the list `["a", "b", "b"]` and say how many instances result.
9. (Scenario) A data source `data "docker_network" "shared" { name = "shared" }` fails at plan time with a "not found" error on a laptop where the network has not been created. Give two ways to handle the situation and say which you prefer for a shared platform network.
10. (Practical) The apply of a 12-resource stack hits an API rate limit. Which flag reduces concurrency, what is its default value, and what is the downside of lowering it?

## 12. Practical assignment

**Context.** Brewbase wants a fourth container, `inventory-api`, added to the local stack, and wants to remove the `cache` service from the developer profile. The team lead insists that neither change may restart the other containers.

**Requirements.**

1. Starting from your LAB03 `for_each` solution, add `inventory` (stand-in image `nginx:1.27-alpine`, no published port) to the `services` map.
2. Guard the database so that it cannot be destroyed by accident: since `prevent_destroy` cannot depend on `each.key` in Terraform, put the database in its own `docker_container.db` resource with `prevent_destroy = true` and keep the others in the `for_each` resource. Explain in the README how this changes the cleanup procedure.
3. Add a `check` block that warns when the `orders` container is not running (use a data source or an attribute of the resource) and a precondition that rejects `:latest` tags.
4. Produce three saved plans (`plan -out`) and summarise their `Plan:` lines: adding `inventory`, removing `cache`, and removing `cache` in the `count`-based version from the lab.

**Acceptance criteria (testable).**

- Adding `inventory` produces `Plan: 2 to add, 0 to change, 0 to destroy.` (container and image object) and no other resource changes.
- Removing `cache` from the `for_each` stack plans only the cache container and its image to be destroyed.
- `terraform plan` with a service image ending `:latest` fails with your message.
- `terraform destroy` is blocked by `prevent_destroy` until the argument is removed, and your README documents the steps to remove it and destroy.
- `terraform show -json <plan> | jq` can list the addresses of the changed resources, and the README shows the command.

Hints are in [`exercises/L03_hints.md`](../exercises/L03_hints.md); the reference solution and marking notes are in [`exercises/L03_solution.md`](../exercises/L03_solution.md).

## 13. Lesson summary

- Every resource instance has an address; learn to read `type.name`, `type.name["key"]`, `type.name[0]`, `module.x.type.name` and `data.type.name`.
- References create implicit dependencies and therefore the dependency graph, which decides order and parallelism; `depends_on` is for hidden dependencies only.
- Data sources read existing objects; if their arguments are unknown at plan time, the read is deferred and dependants show `(known after apply)`.
- `count` identifies instances by position, `for_each` by key; keys protect you from the index-shift problem.
- `for_each` keys must be known at plan time.
- `lifecycle` offers `create_before_destroy`, `prevent_destroy`, `ignore_changes` and `replace_triggered_by` for replacement, protection and externally managed attributes.
- Preconditions and postconditions stop a run with a clear message; `check` blocks warn and may contain scoped data sources.
- Provisioners are a last resort; `terraform_data` replaces `null_resource` for triggers; the default parallelism is 10.

## 14. Further learning

Optional.

- **Terraform documentation** (HashiCorp): https://developer.hashicorp.com/terraform/docs - the language section covers resources, meta-arguments, `lifecycle` and custom conditions.
- **OpenTofu documentation** (OpenTofu, Linux Foundation): https://opentofu.org/docs/ - note the differences in `lifecycle` handling in recent versions.
- **Terraform Best Practices** (Anton Babenko): https://www.terraform-best-practices.com/ - naming and structuring resources.
