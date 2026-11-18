---
id: C13-L17
course: C13
module: C13-M6
title: Pulumi - infrastructure in a general-purpose language
level: intermediate
type: hands-on
estimated_minutes: 105
prerequisites: [C13-L04, C05-L10]
environment: local-containers
cost: "Free. Pulumi CLI with a local backend and the Docker provider; no cloud accounts or Pulumi Cloud account required."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Docker Engine", "Pulumi CLI 3.140+", "Python 3.12+", "pip / venv"]
diagrams: []
labs: [C13-LAB17]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Pulumi - infrastructure in a general-purpose language

## 1. Lesson introduction

Terraform and OpenTofu use HCL — a purpose-built language that is easy to read but limited when you need loops with complex logic, helper functions, or unit tests with real language semantics. Pulumi is an open-source IaC framework that lets you write infrastructure code in Python, TypeScript, Go, C# or Java. It uses the same resource model (desired state, providers, state files, preview and up), but the program is code, not configuration.

This lesson teaches Pulumi's core model — projects, stacks, state backends, `preview` and `up` — and maps it to Terraform concepts you already know. You will build the Brewbase container stack in Python using a local backend, add a reusable component resource, write a unit test with mocks, and compare the HCL and Python approaches side by side.

**The problem this lesson solves:** the Brewbase team has three Python engineers who find HCL syntax unfamiliar and cannot unit-test their infrastructure code with the tools they know. This lesson shows how Pulumi lets them write infrastructure with the same language and toolchain they use for application code.

## 2. Prerequisites

- [C13-L04](L04_Variables_Outputs_Locals_And_Expressions.md): Terraform resource model, variables, outputs (the concepts map directly to Pulumi).
- C05-L10 (Python functions and classes): needed to write Pulumi component resources.

**Self-check:**

1. What is the Terraform equivalent of a Pulumi stack? (A workspace or a directory-per-environment with its own state.)
2. What does `terraform plan` do? (Shows proposed changes without applying them.)
3. What is a Python class? (A blueprint for creating objects with attributes and methods.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain Pulumi's model (projects, stacks, config, state, `preview`, `up`) and map each concept to its Terraform equivalent.
2. Build the Brewbase container stack in Python with Pulumi using a local state backend.
3. Create a component resource as a Python class for reuse.
4. Compare HCL and general-purpose languages for readability, testing, abstraction and team skills.

## 4. Conceptual explanation

### 4.1 Pulumi's model mapped to Terraform

| Pulumi concept | Terraform / OpenTofu equivalent |
|---|---|
| Project (`Pulumi.yaml`) | Root module directory |
| Stack | Workspace or directory-per-environment |
| `pulumi config` | `terraform.tfvars` / environment variables |
| `pulumi preview` | `terraform plan` |
| `pulumi up` | `terraform apply` |
| `pulumi destroy` | `terraform destroy` |
| `pulumi refresh` | `terraform refresh` |
| State backend | Backend configuration |
| `pulumi login --local` | Local backend (`backend "local" {}`) |
| Resource | `resource` block |
| ComponentResource | Module |
| Output | Output value |
| Stack reference | `terraform_remote_state` |

### 4.2 Project and stack structure

```
brewbase-pulumi/
  Pulumi.yaml          # project name and description
  Pulumi.dev.yaml      # stack config for the dev stack
  __main__.py          # the program
  requirements.txt     # pulumi>=3.0.0, pulumi-docker>=4.0.0
```

`Pulumi.yaml`:
```yaml
name: brewbase
runtime: python
description: Brewbase container stack
```

A stack is a named instance of the project with its own config and state:

```bash
pulumi stack init dev
pulumi stack select dev
pulumi config set replicas 2
```

### 4.3 State backends

Pulumi supports several backends:

| Backend | Command |
|---|---|
| Local (file) | `pulumi login --local` |
| Pulumi Cloud | `pulumi login` (default; free tier available) |
| AWS S3 | `pulumi login s3://my-bucket/pulumi-state` |
| Azure Blob | `pulumi login azblob://container` |
| GCS | `pulumi login gs://my-bucket` |

For this course, `pulumi login --local` stores state in `~/.pulumi/stacks/`.

### 4.4 Writing resources in Python

```python
# __main__.py
import pulumi
import pulumi_docker as docker

config = pulumi.Config()
env = config.get("environment", "dev")

network = docker.Network("brewbase-net",
    name=f"{env}-brewbase-net",
    opts=pulumi.ResourceOptions(
        protect=env == "prod"
    )
)

orders_api = docker.Container("orders-api",
    name=f"{env}-orders-api",
    image="node:22-alpine",
    networks_advanced=[docker.ContainerNetworksAdvancedArgs(
        name=network.name
    )],
    labels=[docker.ContainerLabelArgs(key="environment", value=env)],
    ports=[docker.ContainerPortsArgs(internal=3000, external=3000, ip="127.0.0.1")],
)

pulumi.export("orders_api_name", orders_api.name)
```

### 4.5 Component resources

A `ComponentResource` is Pulumi's equivalent of a Terraform module: a class that creates a logical group of resources.

```python
class BrewbaseService(pulumi.ComponentResource):
    def __init__(self, name: str, image: str, network: docker.Network,
                 env: str, opts=None):
        super().__init__("brewbase:index:BrewbaseService", name, {}, opts)

        child_opts = pulumi.ResourceOptions(parent=self)

        self.container = docker.Container(f"{name}-container",
            name=f"{env}-{name}",
            image=image,
            networks_advanced=[docker.ContainerNetworksAdvancedArgs(
                name=network.name
            )],
            labels=[docker.ContainerLabelArgs(key="environment", value=env)],
            opts=child_opts,
        )

        self.register_outputs({"container_name": self.container.name})
```

### 4.6 Unit testing with mocks

Pulumi provides a `mocks` module for unit testing without creating real resources:

```python
# test_brewbase.py
import pulumi
import unittest

class BrewbaseMocks(pulumi.runtime.Mocks):
    def new_resource(self, args):
        return [args.name + "_id", args.inputs]
    def call(self, args):
        return {}

pulumi.runtime.set_mocks(BrewbaseMocks())

import __main__ as infra

class TestBrewbaseStack(unittest.TestCase):
    @pulumi.runtime.test
    def test_orders_api_has_environment_label(self):
        def check_labels(labels):
            env_labels = [l for l in labels if l["key"] == "environment"]
            self.assertTrue(len(env_labels) > 0, "Missing environment label")
        return infra.orders_api.labels.apply(check_labels)
```

### 4.7 Bridged Terraform providers

Pulumi can use Terraform providers via the `pulumi-terraform-bridge`. Most popular Terraform providers have Pulumi-native packages (e.g., `pulumi-aws`, `pulumi-azure-native`, `pulumi-gcp`). You can also use any Terraform provider directly with `pulumi-terraform`:

```python
import pulumi_terraform as tf
# Use a Terraform provider that does not have a native Pulumi package
```

### Key terms

| Term | Meaning |
|---|---|
| Pulumi project | A directory with `Pulumi.yaml` defining the project name and runtime |
| Pulumi stack | A named instance of a project with its own config and state |
| `pulumi login --local` | Stores Pulumi state in `~/.pulumi/stacks/` without cloud access |
| `pulumi preview` | Shows proposed changes (equivalent to `terraform plan`) |
| `pulumi up` | Applies proposed changes (equivalent to `terraform apply`) |
| ComponentResource | A reusable class that groups related resources (equivalent to a Terraform module) |
| Pulumi mocks | A testing framework that simulates resource creation without calling providers |
| Stack reference | Reads outputs from another stack (equivalent to `terraform_remote_state`) |

## 5. Architecture and working principles

```mermaid
flowchart TD
    subgraph Pulumi["Pulumi project: brewbase"]
        PY["__main__.py\nPython program"]
        CONFIG["Pulumi.dev.yaml\nconfig: environment=dev"]
        STATE["~/.pulumi/stacks/brewbase/dev.json\n(local backend)"]
    end

    subgraph Resources["Docker resources created"]
        NET["docker.Network\ndev-brewbase-net"]
        WEB["docker.Container\ndev-web"]
        API["docker.Container\ndev-orders-api"]
        DB["docker.Container\ndev-postgres"]
    end

    PY -->|reads| CONFIG
    PY -->|reads/writes| STATE
    PY -->|creates| NET
    PY -->|creates| WEB
    PY -->|creates| API
    PY -->|creates| DB
```

## 6. Real-world engineering examples

**TypeScript team:** a team that builds serverless functions in TypeScript uses Pulumi to manage their AWS Lambda and API Gateway resources in TypeScript. They reuse existing Jest tests for their infrastructure unit tests. The same code review process covers application and infrastructure.

**Data engineering team:** a data team uses Pulumi Python to provision BigQuery datasets, Pub/Sub topics, and Cloud Run jobs. They write Pulumi ComponentResources as Python classes, versioned and published as a private PyPI package shared across teams.

**Migration from CDK for Terraform:** HashiCorp archived CDK for Terraform (CDKTF) and recommends migrating to either HCL or Pulumi. Teams migrating to Pulumi benefit from full language semantics and an active development path.

## 7. Technical demonstration

### 7.1 Install Pulumi and set up a local project

```bash
# Install Pulumi CLI
curl -fsSL https://get.pulumi.com | sh
export PATH=$PATH:~/.pulumi/bin

pulumi version
# v3.140.x

# Use local backend (no Pulumi Cloud account needed)
pulumi login --local

# Create project
mkdir brewbase-pulumi && cd brewbase-pulumi
pulumi new python --name brewbase --description "Brewbase containers" --stack dev --yes
```

### 7.2 Add Docker provider and write resources

```bash
# Add pulumi-docker to requirements.txt
echo "pulumi-docker>=4.0.0,<5.0.0" >> requirements.txt
source venv/bin/activate
pip install -r requirements.txt
```

```python
# __main__.py (see Section 4.4)
```

```bash
# Preview changes
pulumi preview

# Apply
pulumi up --yes
```

Expected output:
```
Previewing update (dev):
     Type                   Name                    Plan
 +   pulumi:pulumi:Stack    brewbase-dev            create
 +   docker:index:Network   brewbase-net            create
 +   docker:index:Container orders-api              create

Resources:
    + 3 to create

Do you want to perform this update? yes
Updating (dev):
     Type                   Name                    Status
 +   pulumi:pulumi:Stack    brewbase-dev            created
 +   docker:index:Network   brewbase-net            created
 +   docker:index:Container orders-api              created

Outputs:
    orders_api_name: "dev-orders-api"

Resources:
    + 3 created

Duration: 8s
```

### 7.3 Inspect and destroy

```bash
pulumi stack output
# orders_api_name: "dev-orders-api"

pulumi stack ls
# NAME  LAST UPDATE   RESOURCE COUNT  URL
# dev   1 minute ago  3               n/a

pulumi destroy --yes
```

### 7.4 Run unit tests

```bash
python -m pytest test_brewbase.py -v
```

Expected output:
```
test_brewbase.py::TestBrewbaseStack::test_orders_api_has_environment_label PASSED
1 passed in 0.3s
```

## 8. Hands-on lab

**Lab C13-LAB17:** "Brewbase containers in Pulumi Python"

Re-implement the LAB04 Docker stack in Python with Pulumi's Docker provider and a local backend. Add a `BrewbaseService` component resource and a unit test with mocks. Write a one-page comparison with the HCL version covering readability, testing, abstraction and team skills.

Follow the instructions in [labs/LAB17_Brewbase_Pulumi_Python/README.md](../labs/LAB17_Brewbase_Pulumi_Python/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `error: no Pulumi.yaml project file found` | Running `pulumi` from outside the project directory | `cd` to the directory containing `Pulumi.yaml` |
| `error: stack 'dev' already exists` | Stack was initialised before | Use `pulumi stack select dev` instead of `pulumi stack init dev` |
| `ModuleNotFoundError: No module named 'pulumi_docker'` | Virtual environment not activated or package not installed | Run `source venv/bin/activate && pip install -r requirements.txt` |
| Output is `None` before resources are created | Pulumi outputs are `Output[T]` (lazy); accessed with `.apply()` or awaited in a test | Wrap the access in `.apply(lambda v: ...)` |
| `pulumi up` fails with Docker permission error | Docker socket not accessible | Run `sudo usermod -aG docker $USER` and log out/in |
| State conflicts after `pulumi up` interrupted | Partial state | Run `pulumi refresh` to reconcile, then `pulumi up` again |
| Unit test hangs | `pulumi.runtime.set_mocks` not called before importing the program | Call `set_mocks` before `import __main__` |

## 10. Best practices

1. **Use `pulumi login --local` for local development and learning.** Add a team backend (S3, GCS, Azure Blob) for shared state.
2. **Use `ComponentResource` for any group of resources deployed together more than once.** This is the Pulumi equivalent of a Terraform module.
3. **Write unit tests with mocks for all ComponentResources.** Pulumi mocks run without cloud access and are fast.
4. **Use `pulumi.Config()` for all environment-specific values.** Never hardcode environment names or sizes in `__main__.py`.
5. **Pin provider package versions in `requirements.txt`.** Unpinned packages upgrade on `pip install` and can silently break configurations.
6. **Protect production resources with `ResourceOptions(protect=True)`.** Equivalent to `prevent_destroy` in Terraform.
7. **Keep the `venv/` directory out of version control.** Add it to `.gitignore`; commit only `requirements.txt`.

## 11. Knowledge check

1. What is the Pulumi equivalent of `terraform plan`?
   - a) `pulumi apply`
   - b) `pulumi preview` ✓
   - c) `pulumi refresh`
   - d) `pulumi diff`

2. What is a Pulumi `ComponentResource`?
   - a) A cloud provider plugin
   - b) A Python class that groups related resources for reuse ✓ (equivalent to a Terraform module)
   - c) A state backend
   - d) A Pulumi CLI command

3. What does `pulumi login --local` do?
   - a) Logs in to Pulumi Cloud
   - b) Stores state in `~/.pulumi/stacks/` without requiring a cloud backend ✓
   - c) Downloads provider plugins
   - d) Authenticates to the Docker daemon

4. How are Pulumi unit tests different from Terraform `terraform test`?
   - a) Pulumi tests require cloud access
   - b) Pulumi tests use the full Python test ecosystem (pytest, unittest) with mocks ✓
   - c) Pulumi tests only check formatting
   - d) Pulumi tests are slower

5. CDK for Terraform (CDKTF) was archived. HashiCorp's recommended migration paths are:
   - a) CDK for Terraform and Pulumi are the same thing
   - b) HCL or Pulumi ✓
   - c) CloudFormation or Bicep
   - d) Ansible or Chef

6. What type does a Pulumi resource output have in Python?
   - a) `str`
   - b) `Optional[str]`
   - c) `Output[str]` ✓ (a lazy value resolved after `up`)
   - d) `Future[str]`

## 12. Practical assignment

1. Create a new Pulumi Python project in a local directory using `pulumi login --local`.
2. Write a `__main__.py` that creates a Docker network and deploys three Brewbase services (orders-api, inventory-api, web) using a `BrewbaseService` component resource.
3. Set the environment name as a Pulumi config value and use it to prefix all resource names.
4. Write two unit tests using `pulumi.runtime.set_mocks`: one that asserts each container has an `environment` label, and one that asserts the name follows the `{env}-{name}` convention.
5. Run `pulumi up` and verify the containers start. Write a one-paragraph comparison of the Python code versus the equivalent HCL from LAB04.

## 13. Lesson summary

Pulumi uses general-purpose languages (Python, TypeScript, Go, C#) to describe infrastructure. Its model maps directly to Terraform: projects to root modules, stacks to workspaces, `preview` to `plan`, `up` to `apply`. ComponentResources are reusable classes equivalent to Terraform modules. Unit tests with mocks run without cloud access using the full power of Python's test ecosystem. `pulumi login --local` provides a free, file-based state backend. CDK for Terraform is archived; teams migrating from it should move to HCL or Pulumi.

## 14. Further learning

- Pulumi documentation: [Get started with Python](https://www.pulumi.com/docs/languages-sdks/python/)
- Pulumi documentation: [Component resources](https://www.pulumi.com/docs/concepts/resources/components/)
- Pulumi documentation: [Unit testing](https://www.pulumi.com/docs/using-pulumi/testing/unit/)
- Pulumi Docker provider: [https://www.pulumi.com/registry/packages/docker/](https://www.pulumi.com/registry/packages/docker/)
- Next lesson: [L18 - Cloud-native IaC: CloudFormation, CDK and Bicep](L18_Cloud_Native_IaC_CloudFormation_CDK_And_Bicep.md)
