---
id: C13-L04
course: C13
module: C13-M2
title: Variables, outputs, locals and expressions
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C13-L03]
environment: local-containers
cost: "Free. Docker Engine and public images; no accounts."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Docker Engine", "Terraform 1.16.7 or OpenTofu 1.12.12", "provider kreuzwerker/docker ~> 4.0", "provider hashicorp/local ~> 2.5", "jq"]
diagrams: []
labs: [C13-LAB04]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Variables, outputs, locals and expressions

## 1. Lesson introduction

The Brewbase stack from the last lesson works, but it is one stack. The development team wants a copy on port 8084 for developers and a copy on port 8085 for testers, with two web replicas. Copying the folder and editing it by hand creates two codebases that drift apart. A configuration that cannot accept different inputs is a single-use script.

This lesson turns the configuration into a function: **input variables** go in, resources are created, **outputs** come out. Between them you compute with **locals** and **expressions**: build names and labels, filter and reshape data, render a file from a template, and choose between values. You also learn the precedence rules that decide which of five different places "wins" when a variable is set more than once, and how to keep secrets out of terminals, plans and, where the tool allows it, state.

**The problem this lesson solves:** one reviewed piece of code that produces many differently configured stacks, with inputs that are typed, checked early and visible in one place.

## 2. Prerequisites

- [C13-L03](L03_Resources_Data_Sources_Dependencies_And_Meta_Arguments.md): addresses, `for_each`, `lifecycle` and conditions.
- Reading JSON and YAML shapes (maps and lists) is helpful; [C06-L15](../../06_Bash/lessons/L15_Querying_And_Transforming_JSON_With_Jq.md) covers `jq` if you need it for the lab checks. Basic text templating helps.

**Self-check:**

1. What does `for_each` need as its input? (A map or a set of strings.)
2. What does `~>` mean in a version constraint? (The rightmost number may rise; `~> 4.0` means 4.x.)
3. What is the difference between a list and a map in JSON? (A list is ordered values; a map is values stored under names.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Declare typed input variables with defaults, validation rules, `sensitive` and `nullable` settings and supply them by every supported method.
2. Predict the effective value of a variable from the precedence order.
3. Transform data with locals, `for` expressions, conditionals, splat expressions, dynamic blocks and built-in functions, and test them in `terraform console`.
4. Expose outputs for humans and other configurations, and keep secrets out of plans and state with ephemeral values and write-only arguments where supported.

## 4. Conceptual explanation

### 4.1 Input variables and types

An **input variable** declares a parameter of the configuration:

```hcl
variable "environment" {
  type        = string
  description = "Environment name; used in every resource name."
  default     = "dev"
}
```

Inside the configuration you read it as `var.environment`. A variable without a `default` is **required**: the tool asks for it, or fails in non-interactive mode.

A **type** says what shape of value is accepted. The primitive types are `string`, `number` and `bool`. The **collection** types hold several values of one type: `list(T)` (ordered, duplicates allowed), `set(T)` (unordered, unique) and `map(T)` (named values). The **structural** types combine different types: `object({ name = string, port = number })` has fixed named attributes, and `tuple([string, number])` is a list with a fixed type per position. `any` accepts anything and defers the check. Values are converted automatically when sensible (the string `"8080"` becomes the number 8080), and rejected when not (`"eighty"` is not a number).

Objects can have **optional attributes** with defaults, which is how you give a service description sensible defaults:

```hcl
variable "services" {
  type = map(object({
    image    = string
    port     = optional(number)            # may be omitted; then it is null
    replicas = optional(number, 1)         # may be omitted; then it is 1
    env      = optional(map(string), {})
  }))
}
```

### 4.2 Validation, sensitive and nullable

A **validation** block rejects bad input before any plan is computed:

```hcl
variable "environment" {
  type = string

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment must be one of: dev, test, prod."
  }
}
```

The `condition` is an expression that must be true; the `error_message` is what the user sees. A variable can have several validation blocks. Recent versions of Terraform also allow a validation to refer to other variables or objects; older versions and some OpenTofu releases only allow the variable itself, so check your tool's documentation before relying on that.

`sensitive = true` tells the tool to hide the value in plan and apply output (shown as `(sensitive value)`). It does **not** encrypt anything: the value is still written to the state file in plain text (C13-L06). Treat `sensitive` as a way to avoid leaking secrets into terminals and logs, not as a vault.

`nullable = false` rejects an explicit `null` for the variable (by default `null` is allowed and means "use the default" in a module call context). It is rarely needed in a root module and useful in modules.

`ephemeral = true` (a newer option) marks a variable whose value must not be saved in state or plan files at all; see section 4.9.

### 4.3 Supplying values: the sources

Values can come from five places. **Precedence** decides the winner when a variable is set in several, from lowest to highest:

| Order | Source | Example |
|---|---|---|
| 1 (lowest) | `default` in the variable block | `default = "dev"` |
| 2 | Environment variable `TF_VAR_<name>` | `export TF_VAR_environment=test` |
| 3 | `terraform.tfvars` (and `terraform.tfvars.json`) in the directory | `environment = "test"` |
| 4 | `*.auto.tfvars` and `*.auto.tfvars.json`, in alphabetical order | `prod.auto.tfvars` |
| 5 (highest) | `-var` and `-var-file` on the command line, in the order given (later wins) | `-var-file=dev.tfvars -var environment=x` |

Terraform and OpenTofu read variables the same way. Two practical consequences: a `-var-file` on the command line always beats an environment variable, so a pipeline can set the final word; and a file called `terraform.tfvars` is picked up automatically, which surprises people who then wonder why their `-var-file` seems "partly ignored" (it is not: it overrides, but untouched variables keep the earlier value). A `.tfvars` file contains only assignments, not blocks. Never commit a tfvars file with real secrets; use `TF_VAR_...` from the pipeline's secret store.

If no source supplies a required variable and the run is interactive, the tool prompts; with `-input=false` (used in automation) it fails.

### 4.4 Locals

A **local value** names an expression so you can reuse it. It is not an input and not visible outside the module:

```hcl
locals {
  prefix = "c13-lab04-${var.environment}"

  labels = {
    project     = "brewbase"
    environment = var.environment
  }
}
```

Read it as `local.prefix`. Use locals for naming and tagging conventions, for intermediate reshaping of data, and to give a complicated expression a name that says what it means. Do not use them for trivial constants used once.

### 4.5 Expressions: for, conditionals and splat

A **`for` expression** builds a collection from another. Square brackets give a list, braces give a map (or object):

```hcl
[for s in var.names : upper(s)]                       # list of strings
{ for k, v in var.services : k => v.image }           # map name -> image
[for k, v in var.services : k if v.port != null]      # filter: only services with a port
```

The **conditional operator** `condition ? value_if_true : value_if_false` chooses between two values of compatible type, as in `each.key == "db" ? local.db_env : []`.

A **splat expression** `resource[*].attribute` collects an attribute from every instance of a resource that uses `count`: `docker_container.web[*].name` is a list of names. For `for_each` resources use a `for` expression over `values(...)`, because the instances are a map.

A **dynamic block** generates repeated nested blocks from a collection, where the number of blocks is not fixed:

```hcl
dynamic "ports" {
  for_each = each.value.port == null ? [] : [each.value.port]
  content {
    internal = 80
    external = ports.value
  }
}
```

If `port` is null, the list is empty and no `ports` block is produced; otherwise exactly one. The iterator is named after the block (`ports.value`, `ports.key`). Use `dynamic` only when you must; a static block is easier to read.

### 4.6 Built-in functions

The languages have no user-defined functions, but many built-ins. Those you need most:

| Function | Purpose | Example and result |
|---|---|---|
| `lookup(map, key, default)` | read a map key with a fallback | `lookup({a=1}, "b", 0)` gives `0` |
| `merge(m1, m2, ...)` | combine maps (later wins) | `merge({a=1}, {b=2})` gives `{a=1, b=2}` |
| `cidrsubnet(prefix, newbits, num)` | carve a subnet from a network | `cidrsubnet("10.0.0.0/16", 8, 2)` gives `"10.0.2.0/24"` |
| `templatefile(path, vars)` | render a text template | see below |
| `jsonencode(value)` | value to a JSON string | `jsonencode({a=1})` gives `"{\"a\":1}"` |
| `try(expr, fallback)` | use the fallback if the expression errors | `try(var.x.y, "none")` |
| `can(expr)` | true if the expression evaluates without error | `can(regex("^[a-z]+$", "abc"))` is `true` |

`cidrsubnet("10.0.0.0/16", 8, 2)` adds 8 bits to the /16 prefix, giving /24 networks, and picks network number 2: `10.0.2.0/24`. The numbers are easy to verify by hand: a /16 has 2^8 = 256 possible /24s, numbered 0 to 255, and number 2 starts at third octet 2.

`templatefile` reads a file and substitutes `${...}` expressions, with `%{ for ... }` and `%{ if ... }` directives for repetition and conditions. The `~` after a directive removes the newline, so directives do not leave blank lines.

### 4.7 `terraform console`

`terraform console` opens an interactive prompt (or reads expressions from standard input) where you can evaluate expressions against your configuration: `echo 'merge({a = 1}, {b = 2})' | terraform console`. It is the fastest way to learn a function or debug a `for` expression, and it can read your variables (`var.services`) and the current state. Use it before putting a clever expression into a resource block.

### 4.8 Outputs

An **output** exposes a value after apply:

```hcl
output "summary" {
  description = "What was created."
  value       = { containers = sort([for c in docker_container.svc : c.name]) }
}
```

Outputs are shown after `apply` and stored in state. `terraform output` lists them, `terraform output summary` prints one, `terraform output -json` prints machine-readable JSON, and `terraform output -raw name` prints a string with no quotes, good for scripts. Another configuration can read a root module's outputs through remote state (C13-L07), and a child module returns values to its caller through outputs (C13-L09).

An output whose value depends on a sensitive value must be marked `sensitive = true`, or the tool errors. A sensitive output is shown as `<sensitive>` in the listing. `terraform output -raw name` and `-json` still print the real value, so do not run them where logs are public.

### 4.9 Keeping secrets out of state: ephemeral values and write-only arguments

Anything a resource takes as an argument, such as a database password, is stored in state. **Ephemeral values** are a newer mechanism that never reaches state or plan files. An **ephemeral variable** is declared with `ephemeral = true`; an **ephemeral resource** (an `ephemeral` block) fetches a secret during the run; a **write-only argument** (named like `password_wo`, usually with a companion `password_wo_version`) sends the value to the provider without storing it. A configuration might read a password from a secrets manager with an ephemeral resource and pass it to the database resource's write-only argument.

Support is **uneven**. Terraform added these features across versions 1.10 to 1.12 (ephemeral values first, write-only arguments after); OpenTofu documents its ephemerality as aiming for compatibility with Terraform's, and adds it in its own release schedule. Provider support is also needed: a resource only has a `_wo` argument if its provider added one. Check the documentation for your tool, version and provider before relying on it. Where it is not available, the fallbacks are to keep secrets out of the configuration (generate the password in the platform, or use an external secret store), to protect the state (encryption: OpenTofu client-side state encryption, or an encrypted remote backend), and to restrict who can read it.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Input variable | A typed parameter of a configuration | A local value |
| Local value | A named expression inside a module | An input or an output |
| Output | A value exposed after apply | A log line |
| Object / map | Fixed named attributes of any types / named values of one type | Each other |
| Precedence | Which source wins when a variable is set more than once | Order of blocks |
| `sensitive` | Hide the value in output | Encrypt the value |
| Ephemeral | Never stored in state or plan | Sensitive |
| Splat / `for` expression | Ways to collect or reshape values | Loops with side effects |
| Dynamic block | Generates repeated nested blocks from a collection | A resource `for_each` |

## 5. Architecture and working principles

Variables and outputs are the interface of a configuration, and locals and expressions are its internals. Two ideas explain most of the behaviour.

### 5.1 When values are evaluated

1. **Input variables** are resolved first: the tool collects values from all sources, applies the precedence order, converts them to the declared type and runs the validation rules. A failure here stops the run before any plan.
2. **Locals and expressions** are evaluated lazily, as part of building the graph. An expression that refers to a resource attribute that does not exist yet yields an *unknown* value, shown as `(known after apply)`.
3. **Unknown values spread.** If a value is unknown, every expression built from it is unknown too. That is why `for_each` keys must be known at plan time: an unknown key would mean an unknown number of instances.
4. **Outputs** are evaluated last, after apply, and written to state.

This is also why `terraform console` shows `(known after apply)` for resource attributes of resources that have not been created yet.

### 5.2 Data flow in the Brewbase stack

`dev.tfvars` supplies `environment` and `services`. Locals turn `services` into `instances`, one entry per replica, and a `prefix`. `docker_container.svc` uses `for_each` over `local.instances`. The container block uses dynamic blocks for ports and labels. A `local_file` renders a template with `templatefile` and writes `rendered/dev.env`. The outputs read container names and ports back. Nothing in the container block repeats a literal that also appears in a variable; changing the variable changes everything that depends on it, which is the point.

### 5.3 State and workspaces keep stacks apart

Two stacks from one code base must not share state, or the second `apply` would try to turn the first stack into the second (it would plan to destroy dev to create test). Because names include the environment, resources do not collide, but the *state* must still be separate. This lab keeps two local state files (`-state=dev.tfstate`, `-state=test.tfstate`). Real teams use separate backends or directories per environment, taught in [C13-L10](L10_Multiple_Environments_Workspaces_Directories_And_Promotion.md). The state concepts themselves are in [C13-L06](L06_Understanding_And_Managing_State.md).

### 5.4 Types are a contract

An `object` or `map(object(...))` type is a schema for the caller. Adding `optional(number, 1)` for `replicas` lets old tfvars files keep working when you add a new setting (backward compatible); making it required would break every existing caller. Treat variable types the way you treat an API: changing them is a breaking change for everyone who uses the module or the tfvars files.

## 6. Real-world engineering examples

**Example 1: three environments, one set of code.** The Brewbase team keeps `dev.tfvars`, `test.tfvars` and `prod.tfvars` in the repository. The pull request that changes `prod.tfvars` is reviewed by the owner of production; the code that creates resources is reviewed by the platform team. Variables carry the *differences* between environments, and review rules follow the files.

**Example 2: the typo caught before it costs money.** A variable `replicas` has a validation that says 1 to 5. Someone types `50` instead of `5` in a tfvars file. The run fails at variable validation, in seconds, with the team's own message, instead of creating fifty containers. Validation moves the failure from "after apply, on the bill" to "before plan, in the pull request".

**Example 3: the password in the CI log.** A pipeline prints `terraform output -json` to its log for debugging. The output includes a connection string marked `sensitive`. Marking it sensitive hid it in the plan, but `-json` prints real values. The team removes the print, rotates the password and adds a rule that pipelines never run `output -json` without selecting a non-sensitive output. (Illustrative scenario.)

## 7. Technical demonstration

Ubuntu 24.04 with Docker. The complete working files are in LAB04.

### 7.1 Try expressions first

```bash
mkdir -p ~/c13-demo04 && cd ~/c13-demo04 && terraform init -input=false >/dev/null
echo 'cidrsubnet("10.0.0.0/16", 8, 2)' | terraform console
echo '{ for k, v in { a = 1, b = 2, c = 3 } : k => v * 10 if v > 1 }' | terraform console
echo 'try(lookup({a = 1}, "z"), "fallback")' | terraform console
echo '[for s in ["db", "cache"] : upper(s)]' | terraform console
```

```text
"10.0.2.0/24"
{
  "b" = 20
  "c" = 30
}
"fallback"
[
  "DB",
  "CACHE",
]
```

In the first block there is no configuration yet, so `init` has nothing to download; the console still evaluates pure functions. The `for` expression multiplies values and keeps only those greater than 1, which is why key `a` is missing. `try` returns the fallback because `lookup` without a default fails for a missing key.

### 7.2 Variable files and precedence

Create `variables.tf` with a variable `environment` (default `"dev"`) and a `dev.tfvars` containing `environment = "dev"`, `test.tfvars` with `environment = "test"`. Then:

```bash
echo 'var.environment' | terraform console
echo 'var.environment' | TF_VAR_environment=test terraform console
echo 'var.environment' | TF_VAR_environment=test terraform console -var-file=dev.tfvars
echo 'var.environment' | terraform console -var-file=dev.tfvars -var environment=prod
```

```text
"dev"
"test"
"dev"
"prod"
```

Line by line: the default alone gives `dev`; the environment variable beats the default; `-var-file` beats the environment variable; and `-var` placed after `-var-file` beats the file, because later command-line options win.

### 7.3 A validation failure

```bash
terraform plan -var environment=staging
```

```text
Error: Invalid value for variable

  on variables.tf line 1:
   1: variable "environment" {
    var.environment is "staging"

environment must be one of: dev, test, prod.

This was checked by the validation rule at variables.tf:5,3-13.
```

The first lines name the variable, its value and your message. The text is abridged; your run will show the real file positions.

### 7.4 Sensitive values

```hcl
variable "db_password" {
  type      = string
  default   = "lab-only-password"
  sensitive = true
}

output "connection_string" {
  value     = "postgres://brewbase:${var.db_password}@db:5432/brewbase"
  sensitive = true
}
```

```bash
terraform apply -auto-approve
terraform output
terraform output -raw connection_string
```

```text
connection_string = <sensitive>
postgres://brewbase:lab-only-password@db:5432/brewbase
```

The listing hides the value; `-raw` shows it. Now look at the state with `grep lab-only-password terraform.tfstate`: the password is there in clear text. `sensitive` hides output, it does not protect state. That is a core lesson of C13-L06.

### 7.5 `templatefile` and a directive loop

`templates/orders.env.tftpl`:

```text
# generated for ${environment}
APP_ENV=${environment}
%{ for name, svc in services ~}
%{ if svc.port != null ~}
${upper(name)}_HOST_PORT=${svc.port}
%{ endif ~}
%{ endfor ~}
```

With `environment = "dev"` and a service `web` with port 8084 and `db` with no port, the rendered file is:

```text
# generated for dev
APP_ENV=dev
WEB_HOST_PORT=8084
```

The services without a port produce no line, because of the `if`. Without the `~` markers each directive would leave a blank line.

### 7.6 The two stacks from one codebase

```bash
terraform apply -var-file=dev.tfvars  -state=dev.tfstate
terraform apply -var-file=test.tfvars -state=test.tfstate
docker ps --filter name=c13-lab04- --format '{{.Names}}\t{{.Ports}}'
```

```text
c13-lab04-dev-db-1       5432/tcp
c13-lab04-dev-cache-1    6379/tcp
c13-lab04-dev-web-1      0.0.0.0:8084->80/tcp
c13-lab04-test-db-1      5432/tcp
c13-lab04-test-cache-1   6379/tcp
c13-lab04-test-web-1     0.0.0.0:8085->80/tcp
c13-lab04-test-web-2     80/tcp
```

(Order and port columns vary slightly by Docker version.) Seven containers, from one code base, in two stacks with two state files. Only the first replica of `web` publishes the host port, since two containers cannot share one host port.

### 7.7 Common errors

| Message | Cause | Fix |
|---|---|---|
| `Invalid value for input variable ... a number is required` | A string that is not a number in a tfvars file | Fix the value or the declared type |
| `Output refers to sensitive values` | An output uses a sensitive value but is not marked sensitive | Add `sensitive = true` (or remove the secret from the output) |
| `Inconsistent conditional result types` | The two branches of `? :` have different types | Make both branches the same type (for example both `list(string)`) |
| `Unsupported attribute; This object does not have an attribute named "x"` | Accessing an attribute that the object type does not declare | Add it to the type, or check spelling |
| `Invalid function argument` in `templatefile` | A template uses a variable not passed in the map | Pass it in |
| `Variables not allowed` | A variable referenced inside a `.tfvars` file | tfvars files hold literal values only |

## 8. Hands-on lab

**Lab C13-LAB04: Parameterise the Brewbase stack.** You start from a hard-coded stack and produce typed, validated variables, locals, a rendered env file and outputs; the check proves two coexisting environments. Full instructions and the `check.sh` validator are in [`labs/LAB04_Parameterise_The_Brewbase_Stack/`](../labs/LAB04_Parameterise_The_Brewbase_Stack/README.md).

- **Objective:** `dev.tfvars` and `test.tfvars` produce two different stacks from the same code.
- **Environment and cost:** local Docker, public images; free.
- **Tools:** Terraform 1.16.7 or OpenTofu 1.12.12, `kreuzwerker/docker ~> 4.0`, `hashicorp/local ~> 2.5`, `jq`.
- **Validation:** `bash check.sh` applies both stacks and tests validation, precedence, sensitivity and clean plans.
- **Cleanup:** `bash cleanup.sh`; verify with `docker ps -a --filter name=c13-lab04-` (empty).

## 9. Common mistakes and troubleshooting

- **Believing `sensitive` protects secrets.** It hides values in output. State still holds them in clear text, and `output -raw` / `-json` print them. Protect the state (C13-L06, C13-L07) and avoid putting secrets in configuration at all.
- **Committing secrets in tfvars files.** Anything committed is in Git history for ever. Pass secrets as `TF_VAR_...` from a secret store, or use ephemeral values where supported.
- **Forgetting that `terraform.tfvars` and `*.auto.tfvars` load automatically.** A stray file changes results without any flag. List the files in a directory when a value is a surprise, and use the precedence table.
- **`any` everywhere.** It disables type checking and defers errors to apply time. Prefer exact `object` types, with `optional()` for defaults.
- **Complex expressions without testing.** Try them in `terraform console` first. A nested `for` with a filter and a conditional that you cannot read is a bug waiting for a reviewer.
- **Returning to `count` with lists from `for` expressions.** Build maps keyed by stable names instead (lesson C13-L03).
- **Dynamic blocks for everything.** They reduce readability. Use them only where the number of blocks genuinely varies.
- **Changing a variable's type in a shared configuration** without telling callers. This is a breaking change.
- **Two stacks, one state file.** The second apply tries to turn the first into the second. Always give each stack its own state.

**Debugging procedure for "the value is not what I expected".** (1) Ask the console: `terraform console -var-file=...` and print `var.x`. (2) Check the precedence table: environment variable, `terraform.tfvars`, `*.auto.tfvars`, command line. (3) For a computed value, print each local in the console to find where it diverges. (4) For `(known after apply)` where you expected a value, find which resource attribute it depends on.

## 10. Best practices

- **Type and describe every variable.** A `description` is the documentation that the registry and `terraform-docs` use; a precise `type` is a contract.
- **Validate at the boundary.** Put rules for allowed values, ranges and formats in `validation` blocks with messages that tell the reader how to fix the input.
- **Keep variables few and meaningful.** Each variable is an interface that must be maintained. Prefer one object variable with optional attributes over fifteen loose ones when they describe one thing.
- **Name by convention with locals.** One `prefix` local that includes the environment prevents collisions and makes listings readable.
- **Use `try` and `can` sparingly.** They hide errors. Prefer fixing the input shape.
- **Mark secrets sensitive and keep them out of files.** And remember state.
- **Document outputs** and expose only what consumers need; every output is an interface too.
- **Separate environment differences into tfvars files,** reviewed by the right owners, rather than into `if` branches in the code.
- **Check version support** before using ephemeral values or write-only arguments, and record the minimum tool and provider versions in `required_version` and `required_providers`.

## 11. Knowledge check

Answers and explanations are in [`exercises/L04_answers.md`](../exercises/L04_answers.md).

1. (Multiple choice) A variable `environment` has default `"dev"`. `TF_VAR_environment=test` is exported, a `terraform.tfvars` file says `"stage"`, and you run `terraform plan -var-file=other.tfvars` where `other.tfvars` says `"prod"`. Which value applies? a) `dev`; b) `test`; c) `stage`; d) `prod`.
2. (Multiple choice) Which type describes "a map from service name to a record with an image string and an optional port"? a) `list(string)`; b) `map(object({ image = string, port = optional(number) }))`; c) `set(any)`; d) `tuple([string, number])`.
3. (Prediction) What does `cidrsubnet("10.0.0.0/16", 8, 5)` return, and how many addresses are in the result? Show the reasoning.
4. (Conceptual) A teammate says "I marked the password variable `sensitive`, so it is safe." List two ways the password can still be read.
5. (Scenario) A plan that worked yesterday now shows `WEB_HOST_PORT=9000` in the rendered file, but your tfvars says 8084. Name three places to look, in order.
6. (Practical) Write a `for` expression that turns `{ db = { port = null }, web = { port = 8084 } }` (variable `services`) into a map containing only the services that have a port, keyed by name with the port as value.
7. (Conceptual) Explain the difference between `sensitive = true` and `ephemeral = true`, and say why support for ephemeral values depends on both the tool version and the provider.
8. (Scenario) A validation rule says `replicas` must be between 1 and 5. A pull request sets `replicas = 7` in `prod.tfvars`. At what point does the run fail, and what does the reviewer see?
9. (Practical) Which commands print (a) a human-readable list of outputs, (b) one output as plain text for a script, (c) all outputs as JSON? What is the risk of (c) in a CI log?
10. (Conceptual) Why must `for_each` keys be known at plan time, in terms of how values are evaluated?

## 12. Practical assignment

**Context.** The Brewbase team needs a `prod.tfvars` for the local lab stack (to practise the review flow) and a way for pipelines to inject the database password without a file.

**Requirements.**

1. Starting from your LAB04 solution, add `prod.tfvars` with `web` on port 8086 with three replicas and `cache` using a different environment variable `MAXMEMORY=64mb` through `env`.
2. Add a validation that rejects a `services` map that has no `db` entry, and one that rejects two services that publish the same host port. Write the tests as `terraform plan` commands with `-var` or temporary tfvars files that must fail, and capture the error messages.
3. Change `db_password` so that it has no default; supply it only through `TF_VAR_db_password`. Show that `terraform plan` output hides it, and show where it still appears (state). Write a short note (80 to 120 words) on how you would protect it in a team.
4. Add an output `web_urls` that lists `http://localhost:<port>` for every published port, and confirm `terraform output -json web_urls` is valid JSON with `jq .`.

**Acceptance criteria (testable).**

- `terraform plan -var-file=prod.tfvars -state=prod.tfstate` succeeds and shows 5 containers (db, cache, three web replicas) plus network, local file and image objects.
- `replicas = 6` for `web` fails validation with your message.
- A `services` map without `db` fails with your message; two services with the same port fail with your message.
- Without `TF_VAR_db_password` the plan fails in non-interactive mode (`-input=false`); with it, the plan succeeds and the password does not appear in plan output.
- `terraform output -json web_urls | jq .` prints a JSON list.

Hints are in [`exercises/L04_hints.md`](../exercises/L04_hints.md); the reference solution and marking notes are in [`exercises/L04_solution.md`](../exercises/L04_solution.md).

## 13. Lesson summary

- Input variables are the typed interface of a configuration; `object` types with `optional()` give structured defaults.
- `validation` blocks reject bad input before planning; `sensitive` hides output but does not encrypt state; `nullable` controls explicit nulls; `ephemeral` keeps values out of state where supported.
- Precedence, lowest to highest: default, `TF_VAR_` environment, `terraform.tfvars`, `*.auto.tfvars`, then `-var` and `-var-file` in the order given.
- Locals name expressions; `for` expressions, conditionals, splat and dynamic blocks reshape data; built-in functions such as `merge`, `lookup`, `cidrsubnet`, `templatefile`, `jsonencode`, `try` and `can` cover most needs.
- `terraform console` is the place to test an expression before using it.
- Outputs expose values after apply: `output`, `output -raw` and `output -json`; sensitive outputs must be marked and still print with `-raw`/`-json`.
- Unknown values spread through expressions, which is why `for_each` keys must be known at plan time.
- Two stacks from one code base need two states; ephemeral values and write-only arguments differ by tool version and provider.

## 14. Further learning

Optional.

- **Terraform documentation** (HashiCorp): https://developer.hashicorp.com/terraform/docs - language sections on variables, expressions and functions.
- **OpenTofu documentation** (OpenTofu, Linux Foundation): https://opentofu.org/docs/ - the same topics, with notes on version differences.
- **Terraform Best Practices** (Anton Babenko): https://www.terraform-best-practices.com/ - naming, variables and code style.
- **HashiCorp Terraform tutorials**: https://developer.hashicorp.com/terraform/tutorials - hands-on exercises on variables and outputs.
