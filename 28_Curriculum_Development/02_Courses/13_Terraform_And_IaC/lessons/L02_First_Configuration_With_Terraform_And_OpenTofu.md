---
id: C13-L02
course: C13
module: C13-M1
title: First configuration with Terraform and OpenTofu
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C13-L01, C12-L04]
environment: local-containers
cost: "Free. Docker Engine, a public nginx image and two provider downloads; no accounts."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Docker Engine", "Terraform 1.16.7", "OpenTofu 1.12.12", "provider kreuzwerker/docker ~> 4.0", "provider hashicorp/local ~> 2.5", "curl"]
diagrams: [C13-D02]
labs: [C13-LAB02]
deprecations: [DEP-09]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# First configuration with Terraform and OpenTofu

## 1. Lesson introduction

The Brewbase web front end is a container. Today a developer starts it with a `docker run` command copied from a wiki page; the port, the image tag and the mounted folder live in that developer's shell history. A new colleague runs a slightly different command and gets a slightly different result.

In this lesson you write your first **configuration**: a few text files that say "this image, this container, this published port". You then run the same workflow every Terraform and OpenTofu project uses: `init`, `fmt`, `validate`, `plan`, `apply`, `destroy`. You do it twice, first with Terraform and then with OpenTofu, using the *same file*, so you see for yourself what the two tools share. Everything runs on your own machine against Docker, so there is nothing to pay for and nothing in a cloud to forget to delete.

By the end you can read a plan symbol by symbol, say why a `.terraform.lock.hcl` file belongs in Git while the `.terraform` directory does not, and explain why one configuration can run under two different binaries.

**The problem this lesson solves:** turning "a command someone remembers" into a reviewed, repeatable, version-pinned description that two engineers (and two tools) run identically.

## 2. Prerequisites

- [C13-L01](L01_Why_Infrastructure_As_Code.md): desired state, idempotence and the Terraform/OpenTofu split.
- [C12-L04](../../12_Docker/lessons/L04_Container_Lifecycle_Signals_And_The_Docker_CLI.md): you can run, stop and remove a container, and you know that `-p 8080:80` publishes a port.
- A Linux shell, Docker Engine and `curl`. Basic text editing.

**Self-check:**

1. What does `docker run -p 8082:80 nginx:1.27-alpine` publish? (Container port 80 on host port 8082.)
2. Why is `latest` a poor image tag for something you want to reproduce? (It points to different images over time.)
3. What is the difference between a file and a directory path that is *absolute*? (An absolute path starts at the filesystem root and does not depend on the current directory.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Install Terraform and OpenTofu side by side and switch between versions with a version manager or pinned downloads.
2. Write a configuration with `terraform` and `required_providers` blocks, a provider and resources in HCL.
3. Run `init`, `fmt`, `validate`, `plan`, `apply` and `destroy` and read a plan's create, update, replace and destroy symbols.
4. Explain the dependency lock file and provider registries, and why the same configuration runs on both tools.

## 4. Conceptual explanation

### 4.1 HCL: blocks, arguments and attributes

Terraform and OpenTofu configurations are written in **HCL** (HashiCorp Configuration Language). HCL has two building parts.

A **block** is a container with a type, optional labels and a body in braces:

```hcl
resource "docker_container" "web" {
  name = "c13-lab02-web"
}
```

Here `resource` is the block type, `"docker_container"` and `"web"` are its two labels, and the body holds **arguments**. An **argument** assigns a value to a name inside a block: `name = "c13-lab02-web"`. Blocks can nest (`ports { ... }` inside a container). The values you read back from something that exists (such as an ID the platform assigned) are **attributes**; you refer to them as `docker_image.web.image_id`.

Comments start with `#` or `//`, or sit between `/*` and `*/`. Strings use double quotes; `${...}` inside a string inserts a value, as in `"${path.module}/site"`. Indentation is two spaces by convention and `terraform fmt` enforces it.

### 4.2 Files in a root module

All `.tf` files in one directory together form the **root module** (more on modules in [C13-L09](L09_Designing_Reusable_Modules.md)). The tool reads them all and merges them; file names are for humans. A common split is `main.tf` for resources, `variables.tf`, `outputs.tf` and `versions.tf` (for the `terraform` block). For a first lab a single `main.tf` is fine.

### 4.3 The terraform block and version constraints

A `terraform` block configures the tool itself:

```hcl
terraform {
  required_version = ">= 1.6.0"

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.0"
    }
  }
}
```

`required_version` limits which versions of the *binary* may run the configuration. `required_providers` lists each provider by a local name (`docker`), its **source address** and a **version constraint**.

A **constraint** is a rule for acceptable versions. The operators are `=` (exactly), `!=` (not this one), `>`, `>=`, `<`, `<=`, and `~>`, the **pessimistic constraint** that allows only the last number you wrote to rise. `~> 4.0` means at least 4.0 and below 5.0; `~> 4.7.0` means at least 4.7.0 and below 4.8.0. Providers follow semantic versioning, so `~> 4.0` accepts new features and fixes but not a new major version with breaking changes.

### 4.4 Providers and registries

A **provider** is a plugin, a separate program, that translates your resource blocks into API calls for one platform: Docker, AWS, Azure, GitHub, a local filesystem. The tool itself knows nothing about Docker; the provider does. A provider's **source address** has the form `[hostname/]namespace/type`. `kreuzwerker/docker` is shorthand for `registry.terraform.io/kreuzwerker/docker` in Terraform and for `registry.opentofu.org/kreuzwerker/docker` in OpenTofu, because each tool has its own default **registry**, the service from which `init` downloads providers (and modules). `hashicorp/local` is the provider for local files; `hashicorp/random` and `hashicorp/null` are small utility providers you will meet later.

The registries carry the same well-known providers, and both tools speak the same plugin protocol. That is the technical reason one configuration runs on both: the tool is a thin engine, the provider does the work, and the engine-to-provider conversation is shared.

### 4.5 The workflow commands

| Command | What it does | Changes anything real? |
|---|---|---|
| `init` | Downloads providers (and modules), writes `.terraform/` and the lock file, sets up the backend | No |
| `fmt` | Rewrites files into the canonical style | Only your files |
| `validate` | Checks syntax and internal consistency without contacting any platform | No |
| `plan` | Computes and shows what would change | No |
| `apply` | Shows the plan, asks for approval, then makes the changes | Yes |
| `destroy` | Plans and applies the removal of everything in state | Yes |

`apply` asks `Do you want to perform these actions?` and wants the word `yes`. The `-auto-approve` flag skips the question. Use it in disposable labs and in pipelines that applied a plan someone already reviewed. Do not use it at a keyboard against anything you cannot afford to lose: the question is the last chance to read the plan.

### 4.6 Reading a plan

The plan prefixes each resource with a symbol:

| Symbol | Meaning |
|---|---|
| `+` | will be created |
| `-` | will be destroyed |
| `~` | will be updated in place |
| `-/+` | will be replaced: destroyed, then created (the new one starts after the old is gone) |
| `+/-` | replaced with the new one created first (`create_before_destroy`) |
| `<=` | a data source will be read (see L03) |

Values the tool cannot know yet appear as `(known after apply)`, for example the ID of a container that does not exist. A line ending `# forces replacement` names the argument that cannot be changed in place. The last line summarises: `Plan: 3 to add, 0 to change, 0 to destroy.` Always read the plan before approving; a replacement of a database looks like a small change in code and a large one in the plan.

### 4.7 The `.terraform` directory and the lock file

`init` creates two things that look alike and are treated oppositely.

- **`.terraform/`** holds the downloaded provider binaries (and modules). It is a cache that can be rebuilt by `init`. **Never commit it.**
- **`.terraform.lock.hcl`** records, for each provider, the exact version chosen and cryptographic **hashes** of its package. It makes everyone get the same provider build. **Commit it.** It is updated deliberately with `init -upgrade`.

A lock entry looks like:

```hcl
provider "registry.terraform.io/kreuzwerker/docker" {
  version     = "4.7.0"
  constraints = "~> 4.0"
  hashes = [
    "h1:...",
  ]
}
```

(The hash lines are long and shown as `...`.) The version constraint in your configuration says what you are willing to accept; the lock file says what was actually selected. Two engineers with the lock file get the same provider; a pipeline run next month does too.

### 4.8 Two binaries, one language

Terraform and OpenTofu use the names `terraform` and `tofu`. State files and the core language are compatible for configurations that stay within the features both support. They also have their own registries, their own lock file entries (the provider address in the lock file differs) and version numbers that are not aligned: OpenTofu 1.12 is not "Terraform 1.12". Two practical rules follow:

1. Keep a separate working directory (and therefore separate `.terraform/` and lock file) per tool while you learn. Do not rely on one directory serving both.
2. Be careful with `required_version`. A constraint written for Terraform's numbers, such as `>= 1.10`, is also tested against OpenTofu's numbers. The lab uses `>= 1.6.0`, which both satisfy.

OpenTofu also reads files ending in `.tofu`: if `main.tofu` and `main.tf` both exist, the `.tofu` file takes precedence. This lets a repository carry OpenTofu-only features without breaking Terraform users. Treat it as an advanced option.

### 4.9 Installing the tools and switching versions

A **version manager** installs several versions side by side and picks one per directory. `tenv` (from the community project tofuutils) manages both Terraform and OpenTofu; `tfenv` is the older Terraform-only equivalent. You can also install a pinned release yourself, which is what the lab automation does. Section 7.1 shows the commands.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| HCL | The configuration language | JSON or YAML |
| Block / argument / attribute | A container; a value you set; a value you read | Each other |
| Provider | Plugin that talks to one platform's API | A cloud vendor or a module |
| Registry | Service that serves providers and modules | A container registry |
| Version constraint | A rule for acceptable versions (`~> 4.0`) | The version actually installed |
| Lock file | Exact provider versions and hashes, committed | `.terraform/` (cache, not committed) |
| Plan | Computed list of changes | The result of apply |
| Root module | The `.tf` files in the directory you run in | A reusable module |

## 5. Architecture and working principles

```mermaid
%% C13-D02 The core workflow: write, init, plan, apply, destroy
flowchart LR
    w["Write or edit .tf files"] --> i["init: download providers, write lock file and .terraform"]
    i --> f["fmt and validate: style and consistency, no API calls"]
    f --> p["plan: refresh, compare, show changes"]
    p --> r{"Reviewed and approved?"}
    r -->|"no: change the code"| w
    r -->|"yes"| a["apply: call provider APIs in dependency order, write state"]
    a --> p
    a -.->|"when finished with it"| d["destroy: remove everything in state"]
    st[("State file")] <--> p
    st <--> a
    lock[("Lock file: committed")] --- i
```

*Figure 2. The core loop. You go round write, plan, review and apply many times; init is repeated only when providers change; destroy ends the life of the stack.*

1. You write or edit the `.tf` files.
2. `init` downloads the providers you named, records their exact versions in the lock file and prepares the working directory.
3. `fmt` and `validate` catch style and consistency mistakes without contacting any platform.
4. `plan` refreshes real objects, compares them with the configuration and the state, and prints the changes.
5. A person (or a pipeline policy) reviews; if the plan is wrong, you return to the code.
6. `apply` carries out the plan through the provider and records the result in state; planning again should now show no changes.
7. `destroy` removes what the state tracks when the stack is no longer needed.

**Alt text:** A left-to-right flow from writing files through init, format and validate, plan and a review decision to apply; apply loops back to plan, and destroy ends the loop. The state file connects to plan and apply, and the lock file connects to init.

### 5.1 What happens inside `init`

`init` reads `required_providers`, asks the registry which versions satisfy each constraint, picks the newest one that satisfies every constraint, downloads it into `.terraform/providers/`, verifies its checksum, and writes the choice and its hashes to `.terraform.lock.hcl`. If a lock file already exists, `init` uses the version recorded in it even when a newer one is available. That is why upgrades are an explicit act: `init -upgrade`.

### 5.2 How the engine and the provider talk

The binary starts each provider as a child process and talks to it over a local RPC protocol: "here is the planned value of this resource; what would you change?" and later "apply this". The provider turns that into API calls (for Docker, calls to the Docker Engine socket). The state file records the result. Because the protocol is shared, a provider built for one tool usually works with the other.

### 5.3 The state file, briefly

After `apply`, a file named `terraform.tfstate` appears next to your configuration. It records which real objects belong to which resource blocks. You will learn it properly in [C13-L06](L06_Understanding_And_Managing_State.md). For now: do not edit it, do not delete it, and do not commit it.

### 5.4 Choosing a tool per repository

Teams normally pick one tool per repository and pin its version, for example in the CI configuration or in `.terraform-version` and `.opentofu-version` files read by version managers. Switching tools is a deliberate migration. Testing the same configuration with both, as this lab does, is a good portability check and a good way to learn where the tools differ.

## 6. Real-world engineering examples

**Example 1: onboarding in an hour.** A team keeps its local development stack (a database, a cache, the web container) in a Terraform configuration that uses the Docker provider. A new hire clones the repository, runs `terraform init` and `terraform apply`, and has the same ports and image versions as everyone else. When the team upgrades the database image, it is a one-line pull request with a plan attached.

**Example 2: the provider upgrade that nobody noticed.** A pipeline ran `init` without a committed lock file. One night a provider released a new minor version that changed a default; the next morning's plan showed unexpected changes on resources nobody had touched. With the lock file in Git, the pipeline would have used the recorded version until someone ran `init -upgrade` in a reviewed pull request.

**Example 3: evaluating OpenTofu.** A platform team with a Terraform repository copies a non-critical configuration into a scratch directory, runs `tofu init` and `tofu plan`, and compares the plan with Terraform's. The plans match, so the team's concern shifts from "will it work" to "which features and which support model do we want". (Illustrative scenario.)

## 7. Technical demonstration

All commands are for Ubuntu 24.04 with Docker Engine, as a normal user with `sudo` only where shown.

### 7.1 Install both tools, pinned

Option A: download the pinned releases yourself (no package manager state to manage):

```bash
mkdir -p ~/.local/bin && cd "$(mktemp -d)"
TF=1.16.7; TOFU=1.12.12
curl -fsSLO "https://releases.hashicorp.com/terraform/${TF}/terraform_${TF}_linux_amd64.zip"
curl -fsSLO "https://github.com/opentofu/opentofu/releases/download/v${TOFU}/tofu_${TOFU}_linux_amd64.zip"
unzip -o terraform_${TF}_linux_amd64.zip terraform -d ~/.local/bin
unzip -o tofu_${TOFU}_linux_amd64.zip tofu -d ~/.local/bin
export PATH="$HOME/.local/bin:$PATH"
terraform version; tofu version
```

```text
Terraform v1.16.7
on linux_amd64

OpenTofu v1.12.12
on linux_amd64
```

`-fsSL` makes curl fail on HTTP errors, stay quiet, follow redirects. The zip files hold one binary each. Put `export PATH=...` in `~/.bashrc` to keep it. (On a clean Ubuntu you may first need `sudo apt install -y unzip curl`.) Check the download against the published checksums when you install on anything that matters.

Option B: a version manager. `tenv` installs and switches both tools; typical use (verify flags with `tenv --help`, as they can change):

```bash
tenv tf install 1.16.7 && tenv tf use 1.16.7
tenv tofu install 1.12.12 && tenv tofu use 1.12.12
```

Option C: the vendors' package repositories (HashiCorp's apt repository for Terraform; the OpenTofu installer script or its apt/dnf repositories). They are good for a single current version and awkward for pinning several, which is why labs pin by download.

### 7.2 The configuration

Create the lab folder and write `main.tf`:

```bash
mkdir -p ~/c13-demo02 && cd ~/c13-demo02
```

```hcl
terraform {
  required_version = ">= 1.6.0"

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

provider "docker" {}

variable "host_port" {
  type    = number
  default = 8082
}

resource "local_file" "index" {
  filename = "${path.module}/site/index.html"
  content  = "<h1>Brewbase web (stand-in)</h1>\n"
}

resource "docker_image" "web" {
  name         = "nginx:1.27-alpine"
  keep_locally = true
}

resource "docker_container" "web" {
  name  = "c13-lab02-web"
  image = docker_image.web.image_id

  ports {
    internal = 80
    external = var.host_port
  }

  volumes {
    host_path      = abspath("${path.module}/site")
    container_path = "/usr/share/nginx/html"
    read_only      = true
  }

  depends_on = [local_file.index]
}

output "url" {
  value = "http://localhost:${var.host_port}"
}
```

Line by line: the `terraform` block pins the tool and the two providers. `provider "docker" {}` uses the default Docker socket. `docker_image.web` pulls the image; `keep_locally = true` means `destroy` removes the record but not the image from your cache. `docker_container.web` refers to `docker_image.web.image_id`, which is also how it tells the tool "create the image first". The `depends_on` line is needed because nothing in the container block *refers* to the file that creates the mounted folder (the dependency is explained in C13-L03). The `output` prints the address after apply.

### 7.3 init, fmt, validate

```bash
terraform init
```

```text
Initializing the backend...
Initializing provider plugins...
- Finding kreuzwerker/docker versions matching "~> 4.0"...
- Installing kreuzwerker/docker v4.7.0...
...
Terraform has created a lock file .terraform.lock.hcl to record the provider
selections it made above. Include this file in your version control repository...
Terraform has been successfully initialized!
```

The version numbers you see depend on what the registry offers on the day (v4.7.0 was current when this lesson was written). Then:

```bash
terraform fmt        # prints the names of files it rewrote; nothing if already formatted
terraform validate
```

```text
Success! The configuration is valid.
```

`validate` does not contact Docker. It would catch a misspelled argument name or a reference to a resource that does not exist.

### 7.4 plan and apply

```bash
terraform plan
```

```text
Terraform will perform the following actions:

  # docker_container.web will be created
  + resource "docker_container" "web" {
      + id    = (known after apply)
      + image = (known after apply)
      + name  = "c13-lab02-web"
      ...
      + ports {
          + external = 8082
          + internal = 80
          + ip       = "0.0.0.0"
          + protocol = "tcp"
        }
      + volumes {
          + container_path = "/usr/share/nginx/html"
          + host_path      = "/home/you/c13-demo02/site"
          + read_only      = true
        }
    }

  # docker_image.web will be created
  # local_file.index will be created

Plan: 3 to add, 0 to change, 0 to destroy.
```

Output is abridged here (`...`); real output lists every attribute. Notice `(known after apply)` for the container ID and the image ID: neither exists yet. Then:

```bash
terraform apply          # read the plan again, type: yes
curl -s localhost:8082
terraform plan -detailed-exitcode; echo "exit=$?"
```

```text
docker_image.web: Creating...
local_file.index: Creating...
...
docker_container.web: Creation complete after 1s [id=...]

Apply complete! Resources: 3 added, 0 changed, 0 destroyed.

Outputs:

url = "http://localhost:8082"

<h1>Brewbase web (stand-in)</h1>

No changes. Your infrastructure matches the configuration.
exit=0
```

`-detailed-exitcode` makes `plan` exit with 0 for no changes, 2 for changes and 1 for errors, which is what scripts and pipelines test.

### 7.5 Reading symbols on a change

Edit `content` in the `local_file` to `"<h1>Brewbase web v2</h1>\n"` and run `plan` again. The `content` of a `local_file` cannot be changed in place; the provider replaces the file, so you see (illustrative shape):

```text
  # local_file.index must be replaced
-/+ resource "local_file" "index" {
      ~ content  = <<-EOT
          - <h1>Brewbase web (stand-in)</h1>
          + <h1>Brewbase web v2</h1>
        EOT # forces replacement
      ...
    }

Plan: 1 to add, 0 to change, 1 to destroy.
```

Here `-/+` marks the replacement, `~` marks the argument that differs, and `# forces replacement` explains why. A replacement counts as one add and one destroy in the summary. The change to the file does not alter the container, because the container's arguments did not change. Put the old content back, or apply it and watch the page change on the next curl.

### 7.6 destroy, then repeat with OpenTofu

```bash
terraform destroy        # type: yes
docker ps -a --filter name=c13-lab02-web
mkdir ../c13-demo02-tofu && cp main.tf ../c13-demo02-tofu/ && cd ../c13-demo02-tofu
tofu init && tofu apply
```

```text
Destroy complete! Resources: 3 destroyed.
CONTAINER ID   IMAGE   COMMAND   CREATED   STATUS   PORTS   NAMES
```

OpenTofu output has the same shape (its messages say "OpenTofu" instead of "Terraform"). Open the new `.terraform.lock.hcl`: the provider address is `registry.opentofu.org/kreuzwerker/docker`. Same configuration, same result, different registry entry.

### 7.7 Common errors

| Message | Cause | Fix |
|---|---|---|
| `Error: Failed to query available provider packages` | No internet, DNS or proxy problem; registry unreachable | Check connectivity; set a proxy; retry |
| `Error: Unsupported Terraform Core version` | `required_version` excludes your binary | Check `terraform version` against the constraint |
| `Error: Inconsistent dependency lock file` | Constraint in code no longer matches the lock file | `terraform init -upgrade` and review the lock-file diff |
| `Error: Unsupported argument` / `Unsupported block type` | A typo, or an argument that exists in a different provider version | Read the message: it names the file and line; check the provider docs for your version |
| `Error: Cannot connect to the Docker daemon` | Docker not running or no permission for the socket | Start Docker; fix group membership |
| `Error: Invalid reference` | A resource name or attribute that does not exist | Check names and `terraform validate` output |

## 8. Hands-on lab

**Lab C13-LAB02: Run Brewbase web on Docker with both tools.** Full instructions, the starter skeleton, a reference solution and the `check.sh` validator are in [`labs/LAB02_Run_Brewbase_Web_On_Docker_With_Both_Tools/`](../labs/LAB02_Run_Brewbase_Web_On_Docker_With_Both_Tools/README.md).

- **Objective:** write the configuration yourself, apply it with Terraform, destroy it, apply the identical file with OpenTofu.
- **Environment and cost:** local Docker, public `nginx` image; free.
- **Tools:** Terraform 1.16.7, OpenTofu 1.12.12, provider versions as pinned above.
- **Validation:** `bash check.sh` runs the full cycle with each installed tool and prints `PASS`/`FAIL`.
- **Cleanup:** `bash cleanup.sh`; verify with `docker ps -a --filter name=c13-lab02-web` (empty).

## 9. Common mistakes and troubleshooting

- **Committing `.terraform/` or `terraform.tfstate`.** Provider binaries are large and state can hold secrets. Add a `.gitignore` with `.terraform/`, `*.tfstate` and `*.tfstate.*` before the first commit.
- **Not committing `.terraform.lock.hcl`.** Without it each machine may choose a different provider version.
- **Using `-auto-approve` by habit.** It is fine in a throwaway lab. Typing it against shared infrastructure removes your last chance to read the plan.
- **Running `apply` without reading the plan.** `Plan: 1 to add, 0 to change, 1 to destroy` can mean "replace the database". Read every `-/+` line.
- **Unpinned providers.** `version` omitted means "newest allowed"; combined with no lock file it means "different next week".
- **Sharing one working directory between the two tools.** The `.terraform` directory and lock file are written by whichever tool ran last. Use a directory per tool when comparing.
- **Expecting `validate` to find platform errors.** It checks syntax and references only. A port already in use, a wrong image name or a missing permission appears at `plan` or `apply`.
- **Editing a resource and the real object by hand at once.** Your manual change is invisible to the code until the next plan; the plan then proposes to undo it (drift, taught in C13-L08).

**Debugging procedure for a failed command.** Read the message from the top: the first `Error:` line states the summary, followed by the file and line, and a detail paragraph. Fix the first error first, since later ones are often consequences. If the message is about a provider or API, run again with `TF_LOG=DEBUG` (OpenTofu also honours `TF_LOG`) and read the last lines before the failure; C13-L05 teaches this in depth.

## 10. Best practices

- **Pin everything that influences results:** `required_version`, provider versions with `~>` constraints, image tags (never `latest`), and commit the lock file.
- **Run `terraform fmt` and `validate` before every commit.** Formatting differences waste review time. Many teams run them in a pre-commit hook or the pull-request pipeline.
- **Save the plan you reviewed and apply that plan** in automation (`plan -out=tfplan`, then `apply tfplan`). What you reviewed is then exactly what runs.
- **Use `-detailed-exitcode`** in scripts that need to know whether a plan found changes.
- **Name resources for what they are** (`docker_container.web`), not how they are created, and keep names stable; renaming a resource changes its address (C13-L08).
- **Keep labs disposable and idempotent:** a lab that is applied, checked and destroyed in one script is a lab you can run in CI.
- **State your tool.** The README says which binary and version the repository uses, and the CI uses the same.

## 11. Knowledge check

Answers and explanations are in [`exercises/L02_answers.md`](../exercises/L02_answers.md).

1. (Multiple choice) Which version constraint allows `4.7.3` and `4.9.0` but not `5.0.0`? a) `= 4.7.3`; b) `~> 4.7.0`; c) `~> 4.0`; d) `>= 4.0, < 4.8`.
2. (Multiple choice) In a plan, which symbol means "destroy then create a replacement"? a) `~`; b) `+`; c) `-/+`; d) `<=`.
3. (Conceptual) What is the difference between `.terraform/` and `.terraform.lock.hcl`, and which one belongs in Git?
4. (Scenario) You run `terraform apply` twice. The second `plan` shows `No changes`, and `-detailed-exitcode` exits with 0. A colleague then deletes the container with `docker rm -f`. What do you expect the next plan to show, and what exit code?
5. (Prediction) A plan for a new configuration with one `docker_image`, one `docker_container` and one `local_file` ends with a summary line. Write that line, and explain why the container's `id` shows `(known after apply)`.
6. (Conceptual) Give two reasons the same `main.tf` can run under both Terraform and OpenTofu, and one reason you should still keep separate working directories while testing them.
7. (Practical) Write the `required_providers` entry for the `hashicorp/local` provider that accepts any 2.x version from 2.5 upwards. Then say what changes in the lock file if you later widen the constraint but do not run `init -upgrade`.
8. (Scenario) A teammate's `terraform validate` passes but `terraform apply` fails with `port is already allocated`. Explain why `validate` did not catch it and give the next two things to check.
9. (Conceptual) When is `-auto-approve` appropriate, and what should a pipeline do instead to keep the review step?
10. (Practical) Show the commands to create a plan file and apply exactly that plan, and say what happens if the real infrastructure changed between the two commands.

## 12. Practical assignment

**Context.** The Brewbase team wants its web front end defined as code with both tools supported, so that the platform team can compare Terraform and OpenTofu on real configurations.

**Requirements.**

1. Create a repository folder with `main.tf` (or `versions.tf`, `main.tf` and `outputs.tf`) that runs the nginx stand-in on a published port using the Docker provider, as in LAB02, but with these changes: the image tag comes from a variable `web_image` (default `nginx:1.27-alpine`) and the page content comes from a variable `page_title`.
2. Pin the tool version and both providers.
3. Provide a `.gitignore` and commit `.terraform.lock.hcl` for each tool in two separate directories, `terraform/` and `opentofu/`.
4. Add a `README.md` with the exact commands to run the workflow with each tool, and a short table of three differences you observed between the two tools' output or files.

**Acceptance criteria (testable).**

- `init`, `validate` and `plan -detailed-exitcode` run without error with both tools in their own directories.
- After `apply`, `curl` returns a page containing the value of `page_title`.
- Changing `page_title` and running `plan` shows the `local_file` as `-/+` replacement and nothing else changes (state the symbol and the summary line in the README).
- After `destroy`, `docker ps -a` shows no Brewbase containers.
- `git ls-files` lists both lock files and does not list `.terraform/` or any `.tfstate` file.

Hints are in [`exercises/L02_hints.md`](../exercises/L02_hints.md); the reference solution and marking notes are in [`exercises/L02_solution.md`](../exercises/L02_solution.md).

## 13. Lesson summary

- HCL is built from blocks (type, labels, body) and arguments; all `.tf` files in a directory form the root module.
- The `terraform` block pins the binary version and, through `required_providers`, each provider's source and version constraint; `~> 4.0` means 4.x only.
- Providers are plugins that talk to platform APIs; registries (registry.terraform.io, registry.opentofu.org) distribute them, and the two tools share the plugin protocol.
- The workflow is `init`, `fmt`, `validate`, `plan`, `apply`, `destroy`; `plan` is read-only and `-detailed-exitcode` gives 0, 1 or 2.
- Plan symbols: `+` create, `-` destroy, `~` update in place, `-/+` replace, `<=` read; `(known after apply)` marks values that do not exist yet.
- Commit `.terraform.lock.hcl`; never commit `.terraform/` or state.
- Use separate directories per tool while comparing; keep `required_version` constraints satisfiable by both.
- `-auto-approve` removes the final review; use it only for disposable work or for plans already reviewed.

## 14. Further learning

Optional.

- **Terraform documentation** (HashiCorp): https://developer.hashicorp.com/terraform/docs - language and CLI references.
- **OpenTofu documentation** (OpenTofu, Linux Foundation): https://opentofu.org/docs/ - includes a migration guide from Terraform.
- **HashiCorp Terraform tutorials**: https://developer.hashicorp.com/terraform/tutorials - the Docker "get started" track mirrors this lesson.
- **Terraform Best Practices** (Anton Babenko): https://www.terraform-best-practices.com/ - code layout and naming.
