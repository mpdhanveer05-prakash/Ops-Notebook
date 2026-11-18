# C13-L17 Pulumi - infrastructure in a general-purpose language: reference solution and marking notes

The reference code is in `labs/LAB17_Brewbase_Containers_In_Pulumi_Python/`; `solution.sh` applies it. This solution covers the broader practical assignment.

## Project structure

```
c13-lab17/
  __main__.py        program entry point
  components.py      BrewbaseService component resource
  tests/
    test_stack.py    unit tests with mocks
  Pulumi.yaml        project: name, runtime, description
  Pulumi.dev.yaml    stack config (port values, image tags)
  requirements.txt   pulumi>=3.0.0, pulumi-docker>=4.0.0
```

## __main__.py

```python
import pulumi
import pulumi_docker as docker
from components import BrewbaseService

config   = pulumi.Config()
net_name = config.get("network") or "c13-lab17-net"

network  = docker.Network("brewbase-net", name=net_name)

services = {
    "web":        "brewbase/web:1.0.0",
    "orders-api": "brewbase/orders-api:1.0.0",
    "worker":     "brewbase/worker:1.0.0",
    "postgres":   "postgres:16",
}

for name, image in services.items():
    BrewbaseService(name, image, network)
```

## Comparison with HCL (excerpt)

| Concern | HCL | Pulumi Python |
|---|---|---|
| Reuse | `module` blocks | Component class |
| Iteration | `for_each` | `for` loop |
| Conditionals | `condition ? a : b` | `if/else` |
| Testing | `.tftest.hcl`, mock_provider | pytest + pulumi.runtime.Mocks |
| State | Backend (local, pg, S3) | Local `~/.pulumi` or Pulumi Cloud |
| Team skills | HCL / DevOps | Python / developer |

## Marking notes

| Criterion | Evidence |
|---|---|
| `pulumi preview` shows no changes on second run | Re-run after `up` is idempotent |
| Component resource used | `BrewbaseService` class extends `pulumi.ComponentResource` |
| Unit test passes | `pytest tests/` exits 0 |
| Comparison document present | One-page comparison file (`.md` or Pulumi stack output) |
| Local backend used | `Pulumi.yaml` or `pulumi login --local` in setup |

Common errors: forgetting `pulumi.runtime.set_mocks` before importing the program in tests; using a mutable `latest` tag instead of a pinned version; not registering child resource parents (`opts=pulumi.ResourceOptions(parent=self)`).
