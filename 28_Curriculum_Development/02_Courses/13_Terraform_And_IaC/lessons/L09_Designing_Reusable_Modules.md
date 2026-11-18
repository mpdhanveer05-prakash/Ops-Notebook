---
id: C13-L09
course: C13
module: C13-M4
title: Designing reusable modules
level: advanced
type: hands-on
estimated_minutes: 150
prerequisites: [C13-L08]
environment: local-containers
cost: "Free. Docker Engine, git and public images; no accounts."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Docker Engine", "git", "Terraform 1.16.7 or OpenTofu 1.12.12", "provider kreuzwerker/docker ~> 4.0", "terraform-docs (optional)"]
diagrams: [C13-D06]
labs: [C13-LAB09]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Designing reusable modules

## 1. Lesson introduction

By now the Brewbase stack has four services that each need a container, an image, a network attachment, labels and a health check. The same forty lines are copied four times with small differences, and last month a fix to the health check was applied to three of them. Copy-and-paste is how infrastructure code goes wrong slowly.

A **module** is the unit of reuse: a folder of configuration that you call with inputs and that returns outputs. A good module hides the repetitive detail and keeps the intent visible; a bad one is a thin wrapper with forty pass-through variables that nobody can understand. This lesson teaches the design rules that separate the two: how to shape the interface (required and optional inputs, objects, defaults, validation), where modules can come from and how to pin them, how to pass providers (and why reusable modules should not configure them), how to version a module with semantic versioning and tags so that upgrading is safe, and when *not* to write a module at all.

**The problem this lesson solves:** sharing a tested definition of a thing across services and teams without every change becoming a breaking change for someone.

## 2. Prerequisites

- [C13-L08](L08_Import_Refactoring_And_Drift.md): `moved` blocks (needed to refactor inside a module).
- [C13-L04](L04_Variables_Outputs_Locals_And_Expressions.md): variable types, validation, outputs.
- [C13-L03](L03_Resources_Data_Sources_Dependencies_And_Meta_Arguments.md): `for_each`.
- C09-L10 (tags, releases and semantic versioning): the version rules used here.

**Self-check:**

1. What does `?ref=v1.0.0` on a Git URL select? (The Git tag or branch to fetch.)
2. What does a validation block do? (Rejects bad input before the plan.)
3. What does semantic versioning mean by a major version change? (A breaking change.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Design a module interface (inputs, outputs, defaults, validation) that hides detail without hiding intent.
2. Consume modules from local paths, Git tags, registries and OCI sources and pin their versions.
3. Compose root modules from small modules and pass providers explicitly when needed.
4. Version and document a module with semantic versioning, a changelog and generated docs.

## 4. Conceptual explanation

### 4.1 Root and child modules

Every configuration is a **root module**: the directory where you run `init`, `plan` and `apply`. A **child module** is any other directory (or remote package) that the root calls with a `module` block:

```hcl
module "svc" {
  source = "./modules/brewbase-service"

  name    = "c13-lab09-web"
  image   = "nginx:1.27-alpine"
  network = docker_network.net.name
}
```

The arguments (other than `source`, `version`, `count`, `for_each`, `providers` and `depends_on`) are the module's **input variables**. The module returns **outputs**, read as `module.svc.container_name`. A module instance has its own address prefix: resources inside it are `module.svc.docker_container.this`, and with `for_each` on the module `module.svc["db"].docker_container.this` (these addresses appear in plans and state; C13-L03).

### 4.2 Standard layout

```text
brewbase-service/
  main.tf        resources
  variables.tf   inputs
  outputs.tf     outputs
  versions.tf    required_version and required_providers (minimums)
  README.md      what it is for, example call, inputs and outputs
  CHANGELOG.md   what changed in each release
  examples/      one runnable example (optional, recommended)
```

The standard layout is a convention, not a requirement, but readers and tools (the public registries, `terraform-docs`) expect it.

### 4.3 Interface design

The interface is a contract. Design it like an API.

- **Required versus optional.** Make an input required only if there is no sensible default and callers must make a choice (`name`, `image`, `network`). Give everything else a default that produces safe, ordinary behaviour (`env = []`, `port = null` meaning "do not publish").
- **`null` as "not set".** A default of `null` lets the module skip an argument (`dynamic` blocks for optional features); it also lets new optional inputs be added without changing existing behaviour.
- **Object variables for related settings.** One `object` with `optional()` attributes beats six loose variables, and lets you add a field later without a breaking change.
- **Validate at the boundary.** Reject bad names, unpinned image tags, out-of-range numbers, with messages that say how to fix them.
- **Describe everything.** Every variable and output has a `description`; generated documentation depends on it.
- **Few, meaningful outputs.** Expose what callers need (IDs, names, addresses), not every attribute. An output is an interface you must keep stable.
- **Hide detail, keep intent.** The caller says *what* ("a service called web on network X with port 8092"), the module decides *how* (labels, health check, naming conventions). If the caller must understand the module's internals to use it, the abstraction has leaked.
- **Sensible, secure defaults.** A module that defaults to open access teaches everyone to forget to close it.

### 4.4 Module sources and versions

The `source` argument says where the module comes from:

| Source | Example | Version pinned by |
|---|---|---|
| Local path | `./modules/service` | Not versioned: it is the same repository |
| Public or private registry | `source = "terraform-aws-modules/vpc/aws"` | `version = "~> 5.0"` argument |
| Git | `git::https://example.com/org/brewbase-service.git?ref=v1.2.0` | `?ref=` tag, branch or commit |
| GitHub shorthand | `github.com/org/brewbase-service?ref=v1.2.0` | `?ref=` |
| Sub-directory of a repository | `git::https://...//modules/service?ref=v1.2.0` | `?ref=` |
| HTTP archive, S3, GCS | URLs to a zip or tar | The object you publish |
| OCI registry (OpenTofu) | `oci://registry.example.com/brewbase/service?tag=1.2.0` | `tag` or digest |

The `version` argument works only for registry modules; for Git you pin with `ref`. **Always pin to an immutable version**: a tag (and, for strictness, a commit hash, since tags can be moved) rather than a branch such as `main`. Registry sources use constraints like `~> 5.0` and, because the lock file records only providers, not modules, you should pin modules as exactly as your risk appetite requires. `terraform init -upgrade` re-resolves modules after you change a version. OpenTofu's support for OCI registries as module (and provider) sources is an example of a feature that Terraform does not have; Terraform has no OCI module source.

Reading a **community module** critically: check the maintainer and activity, the number of inputs and whether the defaults are safe, whether it configures providers inside (bad), how it handles upgrades (changelog, major versions), whether it needs a version of the provider your lock file does not allow, and whether you could write the 30 lines you need yourself.

### 4.5 Providers in modules

A provider configuration (`provider "docker" { ... }`) belongs in the **root module**. Child modules inherit the root's default provider configurations automatically. A reusable module should **not** contain `provider` blocks: it makes the module impossible to call with `for_each`, `count` or `depends_on`, and impossible to remove cleanly, because the provider configuration is needed to destroy the resources. A module states which providers it *needs* in `required_providers` (as minimum versions), and the root supplies the configuration.

When a module needs **several configurations of one provider** (two regions, two accounts), it declares **`configuration_aliases`**, and the root passes them explicitly:

```hcl
# in the module
terraform {
  required_providers {
    docker = {
      source                = "kreuzwerker/docker"
      configuration_aliases = [docker.remote]
    }
  }
}
resource "docker_container" "remote" {
  provider = docker.remote
  # ...
}
```

```hcl
# in the root
provider "docker" { host = "unix:///var/run/docker.sock" }
provider "docker" {
  alias = "remote"
  host  = "ssh://deploy@build-host"
}

module "svc" {
  source = "./modules/service"
  providers = {
    docker        = docker
    docker.remote = docker.remote
  }
}
```

(The `docker.remote` example is illustrative.) Use explicit passing only when you really need two configurations.

### 4.6 Composition over deep nesting

Prefer a **flat set of small modules composed by the root** to deep trees where module A calls B which calls C. A small module does one job (a service, a network, a database). The root wires outputs of one to inputs of another. Deep nesting hides where a resource comes from, makes plans long and addresses unwieldy (`module.a.module.b.module.c.docker_container.this`), and makes refactoring painful. Two levels (root, then modules) cover most needs.

### 4.7 When not to make a module

Do not write a module for a **single resource** with no added logic (a module that wraps `docker_network` and exposes every argument adds indirection and nothing else); for something used **once**; or before you have **two or three real uses** that show what varies. Duplicate first, then extract: the second copy teaches you the right interface. A module is justified when it carries policy (naming, labels, security defaults), when it combines several resources that always go together, or when many callers need the same tested behaviour.

### 4.8 Versioning, changelog and documentation

Modules are published artefacts with consumers you cannot see. Use **semantic versioning**: **MAJOR** for a breaking change (a required input added, an output removed or renamed, a default changed so that existing callers see differences), **MINOR** for backward-compatible additions (a new optional input with a default that preserves behaviour; a new output), **PATCH** for fixes. The lab's `v1.1.0` is a good minor: it adds `memory_mb` defaulting to `null`, so existing callers plan **no changes**. Adding a required input would be `v2.0.0`.

Tag releases in Git (`git tag v1.1.0`; C09-L10), keep a **CHANGELOG** with upgrade notes, and generate the input and output tables with **`terraform-docs`** from the descriptions in the code, so that the README cannot drift from the interface. Renames inside a module use `moved` blocks (C13-L08) so that consumers' states move on their next apply. Test before releasing: with a runnable `examples/` folder, with `terraform test` (C13-L14), and by planning a representative consumer against the new version.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Root module | The directory you run the tool in | A "main" module |
| Child module | A module called by another | A nested resource |
| Module interface | Inputs, outputs and their types and defaults | Implementation |
| Source / ref | Where a module comes from / which version of it | A resource address |
| `configuration_aliases` | Declares extra provider configurations a module needs | A provider block |
| Composition | Wiring small modules together in the root | Nesting |
| Semantic versioning | MAJOR.MINOR.PATCH rules for compatibility | Marketing version numbers |
| terraform-docs | Tool that generates module documentation from code | A linter |

## 5. Architecture and working principles

```mermaid
%% C13-D06 Root module composing versioned child modules
flowchart TB
    subgraph root["Root module: environments/dev (runs init, plan, apply)"]
        net["docker_network.net"]
        call["module svc, for_each = services"]
        out["output containers"]
    end
    subgraph pkg["Module repository (Git), tags v1.0.0 and v1.1.0"]
        mod["brewbase-service: variables.tf, main.tf, outputs.tf, versions.tf, README, CHANGELOG"]
    end
    prov["provider docker: configured once, in the root"]
    net -->|"network name"| call
    call -->|"source = git::...?ref=v1.1.0"| mod
    mod -->|"container_name, container_id"| out
    prov -.->|"inherited by the module"| mod
```

*Figure 6. A root module calls a version-pinned child module once per service. The provider is configured in the root and inherited; the root wires outputs to inputs.*

1. The root declares shared things (the network) and the provider configuration.
2. The root calls the module with `for_each`, passing the service's settings and the network name.
3. `init` fetches the module at the pinned tag into `.terraform/modules/` and records it.
4. Inside the module, the resources use the inherited provider; they appear in state as `module.svc["db"].docker_container.this`.
5. The module's outputs return to the root, which exposes a summary.

**Alt text:** A root module box with a network, a module call using for_each and an output, pointing to a Git module repository with tagged versions; the provider configured in the root is inherited by the module.

### 5.1 What `init` does for modules

`init` downloads each module source into `.terraform/modules/` and writes `modules.json` listing the source, the resolved version or ref and the local directory. Changing a module's `source` or `ref` requires running `init` again (use `-upgrade` to re-resolve registry constraints). A module is read only at `init`; editing a remote module's tag after the fact (moving a tag) will not be noticed until the next `init -upgrade`, which is another reason never to move tags.

### 5.2 How inputs reach resources

A module call creates a scope: values passed as arguments become `var.*` inside; nothing else from the root is visible inside the module and nothing from inside is visible outside except outputs. This isolation is what makes modules testable and reusable, and what forces you to design the interface deliberately. Resources inside are named by the module's own conventions (`this` is a common name for "the only one of its kind").

### 5.3 Upgrading a module safely

1. Read the CHANGELOG and the release's SemVer class.
2. Change the pinned version in a branch.
3. `init -upgrade`, then `plan` against a representative environment.
4. For a minor or patch release the plan should be empty or limited to documented effects. For a major release read every change.
5. Promote through environments with review (C13-L10).

### 5.4 Interface evolution rules

Additive changes are cheap: a new optional input, a new output. Anything that changes existing behaviour is a major release: renaming or removing inputs or outputs, changing a default so existing plans differ, changing resource addresses without a `moved` block (the plan would destroy and create). Deprecate before removing: keep the old input for one major version with a validation message pointing to the new one.

## 6. Real-world engineering examples

**Example 1: the module that grew a boolean for every case.** A "web service" module started with six inputs. Over a year it gained `enable_x`, `enable_y`, `override_z` until it had sixty, and nobody could predict its plan. The team split it: a small `service` module for the container and health check, and separate modules for the load balancer and DNS, composed in the root. Calls got longer but each part could be understood.

**Example 2: a patch that was not a patch.** A maintainer fixed a label key typo and released `v1.0.1`. Every consumer's next plan showed all containers replaced, because labels changed in place only for some providers and forced replacement for others. The release should have been major, or the typo kept with a deprecation note. The team adds a rule: for every release run `plan` against two real consumers before tagging.

**Example 3: the branch reference.** A team pins `?ref=main`. On Tuesday someone merges a change to the module; Wednesday's pipeline for an unrelated stack suddenly plans changes. They pin tags and add a tool that opens pull requests when a newer tag exists, so upgrades are explicit. (Illustrative scenarios.)

## 7. Technical demonstration

The lab builds the Brewbase service module. Commands for Ubuntu 24.04 with git and Docker.

### 7.1 Call the module

```hcl
module "svc" {
  source   = "git::file:///home/you/c13-lab09/module-repo?ref=v1.0.0"
  for_each = var.services

  name        = "c13-lab09-${each.key}"
  image       = each.value.image
  env         = each.value.env
  port        = each.value.port
  health_test = each.value.health_test
  network     = docker_network.net.name
  labels      = { service = each.key }
}
```

`git::file:///...` clones a local repository: useful for labs and for testing a module before publishing. For a real repository the line would read `git::https://git.example.com/platform/brewbase-service.git?ref=v1.0.0`.

### 7.2 init and addresses

```bash
terraform init
terraform apply -auto-approve
terraform state list
```

```text
Initializing modules...
Downloading git::file:///home/you/c13-lab09/module-repo?ref=v1.0.0 for svc...
- svc in .terraform/modules/svc
...
docker_network.net
module.svc["cache"].docker_container.this
module.svc["cache"].docker_image.this
module.svc["db"].docker_container.this
...
```

Look at `.terraform/modules/modules.json`:

```bash
jq -r '.Modules[] | "\(.Key)\t\(.Source)"' .terraform/modules/modules.json
```

```text
	
svc["cache"]	git::file:///home/you/c13-lab09/module-repo?ref=v1.0.0
```

(Exact keys differ by tool version; the point is that the pinned source is recorded.)

### 7.3 The interface at work: validation

```bash
terraform plan -var 'services={bad={image="nginx:latest"}}'
```

```text
Error: Invalid value for variable

  on .terraform/modules/svc/variables.tf line 14, in variable "image":
    var.image is "nginx:latest"

Pin the image tag: ':latest' is not reproducible.
```

The error comes from inside the module, with the module author's message: the interface protects itself.

### 7.4 Release v1.1.0 and upgrade

In the module repository, add the optional input and the new output, update the changelog, then:

```bash
git add -A && git commit -m "v1.1.0: optional memory_mb" && git tag v1.1.0
cd ../root && sed -i 's#?ref=v1.0.0#?ref=v1.1.0#' main.tf
terraform init -upgrade
terraform plan
```

```text
No changes. Your infrastructure matches the configuration.
```

The new input defaults to `null`, which means "no limit": the same as before. Setting `memory_mb = 128` for one service would then show a change for that service only.

### 7.5 Generate the documentation

```bash
terraform-docs markdown table ~/c13-lab09/module-repo
```

```text
## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_name"></a> [name](#input\_name) | Container name. ... | `string` | n/a | yes |
...
```

`terraform-docs` reads the descriptions, types and defaults from the code. Install it from the project's releases page if you want to try it; it is optional and not needed for the lab. Put the command in a pre-commit hook or a CI check that fails when the README is stale.

### 7.6 A breaking change, for contrast

Make `network` have no default (it already does not) and rename it to `network_name`. Callers now fail with `Unsupported argument; An argument named "network" is not expected here`. That is a major release: `v2.0.0`. A softer path is to keep `network`, add `network_name`, and warn through a validation or a changelog entry for one major version.

### 7.7 Common errors

| Message | Cause | Fix |
|---|---|---|
| `Module not installed` | `init` not run after adding a module or changing `source` | `terraform init` |
| `Unsupported argument` on a module call | Input name typo or older module version | Check the module's `variables.tf` at the pinned ref |
| `Missing required argument` | A required input not supplied | Provide it, or give the input a default if it is truly optional |
| `Failed to download module` | Wrong URL, ref or credentials | Test `git ls-remote <url> <ref>` |
| `Provider configuration not present` when removing a module | The module contained a `provider` block that you removed first | Keep provider blocks in the root; destroy first |
| Plan shows all module resources destroyed and created | A rename inside a new module version without `moved` | Add `moved` blocks to the module and release a fix |

## 8. Hands-on lab

**Lab C13-LAB09: A Brewbase service module.** Extract the module, use it for four services, tag `v1.0.0`, consume it from Git, release `v1.1.0` with a new optional input and upgrade with no changes. Full instructions and `check.sh` are in [`labs/LAB09_A_Brewbase_Service_Module/`](../labs/LAB09_A_Brewbase_Service_Module/README.md).

- **Objective:** upgrading to `v1.1.0` plans no changes for existing services.
- **Environment and cost:** local Docker and git; free.
- **Tools:** Terraform 1.16.7 or OpenTofu 1.12.12, git, `jq`.
- **Validation:** `bash check.sh`.
- **Cleanup:** `bash cleanup.sh`; verify `docker ps -a --filter name=c13-lab09-` is empty.

## 9. Common mistakes and troubleshooting

- **A module per resource.** A pass-through wrapper adds a layer and no value.
- **A module with sixty inputs.** It has become a second language; split it.
- **`provider` blocks inside a reusable module.** It breaks `for_each` and clean removal. Keep them in the root.
- **Pinning to a branch.** The module changes under you. Pin a tag or a commit.
- **Moving or re-using tags.** Consumers cache the old content; checksums and trust break.
- **Changing defaults in a minor release.** Existing callers see differences; that is a major change.
- **Renaming resources inside the module without `moved`.** Consumers' plans destroy and recreate.
- **Outputs that expose whole resource objects.** Callers then depend on every attribute; expose specific values.
- **Deeply nested modules.** Debugging an address like `module.a.module.b.module.c.x.y` is slow.
- **Undocumented modules.** Without a README and generated tables nobody can call them correctly.

**Debugging procedure for "the module upgrade changed things".** (1) `terraform init -upgrade` and `plan`; list the changes. (2) Read the CHANGELOG for that version. (3) `git diff vOLD vNEW` in the module repository. (4) Look for changed defaults, renamed resources (address changes in the plan), new required inputs. (5) If it is a module bug, release a fix (patch or `moved` block); if it is intended, call it a major release and add upgrade notes. (6) Pin the previous version until resolved.

## 10. Best practices

- **Design the interface first,** from the caller's point of view; write the example call before the module.
- **Required inputs only where there is no safe default;** everything else optional with `null` or a safe value.
- **Validate inputs and describe every variable and output.**
- **Keep providers out of reusable modules;** state minimum provider versions in `required_providers`.
- **Pin modules to immutable tags,** and consider commit hashes for strictness; never use branches.
- **Follow SemVer honestly,** write a CHANGELOG, and run `plan` against real consumers before tagging.
- **Generate docs with `terraform-docs`** and check them in CI.
- **Prefer composition,** two levels at most, and extract a module after you have two or three real uses.
- **Use `moved` blocks** for renames, and keep them for several releases.
- **Provide an `examples/` folder** that is also a test fixture.

## 11. Knowledge check

Answers and explanations are in [`exercises/L09_answers.md`](../exercises/L09_answers.md).

1. (Multiple choice) Where should a `provider` block normally live? a) In every child module; b) In the root module; c) In `outputs.tf`; d) In `versions.tf` of the module only.
2. (Multiple choice) Which module `source` is pinned by `?ref=`? a) A local path; b) A registry module; c) A Git URL; d) None of them.
3. (Scenario) A module's v1.2.0 adds an optional input `memory_mb` with default `null`. Is that a major, minor or patch change, and what should a consumer's plan show after upgrading?
4. (Scenario) A maintainer renames an input from `network` to `network_name` and releases it as 1.3.0. What goes wrong for consumers and what should the release number have been?
5. (Conceptual) Give three signs that a module has become too complicated and say what you would do.
6. (Practical) Write the `module` block that calls `./modules/service` for each key of `var.services`, passing `name`, and `network` from `docker_network.net.name`. What is the address of the `docker_container.this` inside the instance with key `db`?
7. (Conceptual) Why should a reusable module not contain a `provider` block, and what does it declare instead?
8. (Multiple choice) Which statement about OCI module sources is correct? a) Terraform supports them and OpenTofu does not; b) OpenTofu supports them and Terraform does not; c) Both support them identically; d) Neither does.
9. (Scenario) You are asked to write a module for one `docker_network` resource used in one place. Argue for or against.
10. (Practical) Describe the steps to upgrade a pinned module from v1.4.2 to v2.0.0 safely in a production configuration.

## 12. Practical assignment

**Context.** The Brewbase team wants a module that other teams can call for any HTTP service, with a health check and standard labels.

**Requirements.**

1. Extend your LAB09 module (or write a new `brewbase-http-service` module) so that it has: required inputs `name`, `image`, `network`; optional `env`, `port`, `labels`, `health_path` (default `"/"`) and `memory_mb`; validation on `name` and `image`; outputs `container_name` and `url` (or `null` when no port is published).
2. Add `examples/basic` that calls the module with local source `../..` and runs with `terraform plan`.
3. Release `v1.0.0`, then `v1.1.0` with one backward-compatible addition, then `v2.0.0` with one deliberate breaking change. Write the CHANGELOG with upgrade notes for v2.0.0.
4. Consume `v1.0.0` from a root with four services; upgrade to `v1.1.0` (no changes); then upgrade to `v2.0.0` and make the necessary caller changes, showing the plan before and after.
5. Write a half-page review of one public community module of your choice (for example from the terraform-aws-modules organisation): its interface size, defaults, provider handling, versioning discipline and anything you would not copy.

**Acceptance criteria (testable).**

- The root plan is clean after the `v1.1.0` upgrade, and `terraform plan` after the `v2.0.0` upgrade shows only the changes that the CHANGELOG predicts.
- `git tag` lists three semantic-version tags; the root pins one of them with `?ref=`.
- The module contains no `provider` block; `versions.tf` states a minimum provider version.
- The generated or hand-written docs list every input with type, default and description.
- `terraform validate` passes in the module and in `examples/basic`; a bad `name` or a `:latest` image fails with your message.

Hints are in [`exercises/L09_hints.md`](../exercises/L09_hints.md); the reference solution and marking notes are in [`exercises/L09_solution.md`](../exercises/L09_solution.md).

## 13. Lesson summary

- A module is a folder of configuration called with inputs and returning outputs; the root module is where you run the tool.
- Design the interface like an API: few required inputs, safe defaults, `null` for "not set", validation, descriptions and few outputs.
- Sources: local path, registry (`version`), Git (`?ref=`), archives, and OCI in OpenTofu; always pin immutable versions.
- Providers are configured in the root; reusable modules declare `required_providers` (minimums) and use `configuration_aliases` when they need several configurations.
- Compose small modules in the root instead of nesting deeply; do not create a module before you have real repeated use.
- Version with SemVer: new optional input is minor; renames, new required inputs and changed defaults are major.
- Keep a CHANGELOG, generate docs with `terraform-docs`, use `moved` blocks for internal renames and test releases against real consumers.
- Read community modules critically before depending on them.

## 14. Further learning

Optional.

- **Terraform documentation** (HashiCorp): https://developer.hashicorp.com/terraform/docs - the modules section, including the module development guidance.
- **OpenTofu documentation** (OpenTofu, Linux Foundation): https://opentofu.org/docs/ - module sources including OCI.
- **terraform-aws-modules** (Anton Babenko and community): https://github.com/terraform-aws-modules - production-grade modules to read critically.
- **Terraform Best Practices** (Anton Babenko): https://www.terraform-best-practices.com/ - module structure and naming.
