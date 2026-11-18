# C13-LAB17 Brewbase containers in Pulumi Python

> Lesson: [C13-L17 Pulumi - infrastructure in a general-purpose language](../../lessons/L17_Pulumi_Infrastructure_In_A_General_Purpose_Language.md) · Tier: `local-containers` · Cost: free · About 30 minutes · Status: draft, not yet run end to end

## Objective

Re-implement the LAB04 Docker stack in Python with Pulumi's Docker provider and a local backend. Add a component resource for reuse across services and a unit test with mocks. Write a one-page comparison with the HCL version. Success: `pulumi preview` shows no changes on a second run and the unit test passes.

## Environment and cost

Ubuntu 24.04 (VM, WSL2 or native) with Docker Engine, Python 3.12, and the Pulumi CLI. Local backend (`pulumi login --local`). No cloud account, no Pulumi Cloud account, no cost.

## Prerequisites

Sections 1 to 7 of C13-L17 and familiarity with Python classes and pytest.

## Tools and versions

```
pulumi version    # 3.x required
python --version  # 3.12 recommended
docker version
```

## What you will build

```
c13-lab17/
  __main__.py        program: network + four services
  components.py      BrewbaseService component resource
  tests/
    test_stack.py    unit test with mocks
  Pulumi.yaml        project: name=brewbase-pulumi, runtime=python
  Pulumi.dev.yaml    stack config
  requirements.txt   pulumi>=3.0.0, pulumi-docker>=4.0.0
  comparison.md      YOU WRITE one-page HCL vs Pulumi comparison
```

## Steps

1. Set up the project.
   ```bash
   mkdir c13-lab17 && cd c13-lab17
   pulumi login --local
   pulumi new python --name brewbase-pulumi --stack dev --yes
   source venv/bin/activate
   pip install "pulumi-docker>=4.0.0"
   ```
2. Write `__main__.py` to create a Docker network and four Brewbase service containers (web, orders-api, worker, postgres).
3. Run `pulumi preview` to see the plan; run `pulumi up --yes` to apply.
4. Run `pulumi preview` again and verify it shows no changes.
5. Extract the container creation into a `BrewbaseService` component class in `components.py` and refactor `__main__.py` to use it.
6. Write `tests/test_stack.py` using `pulumi.runtime.Mocks` to test at least one assertion on the container name or image without touching Docker.
   ```bash
   python -m pytest tests/ -v
   ```
7. Write `comparison.md` with a table comparing HCL and Pulumi Python on: reuse mechanism, iteration, conditionals, testing, state backend, and language skills required.

## Validation

```bash
pulumi preview          # must show no changes
python -m pytest tests/ # must exit 0
test -f comparison.md   # must exist
```

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `pulumi: command not found` | Pulumi CLI not installed | Install from pulumi.com/docs/install |
| `ModuleNotFoundError: pulumi_docker` | Package not installed | `pip install pulumi-docker` inside the venv |
| `TypeError` in mock test | Mock class method signatures wrong | `new_resource` takes `args` (a `MockResourceArgs`); check pulumi.runtime.Mocks docs |
| `pulumi up` fails with Docker error | Docker not running | Start Docker daemon |

## Cleanup

```bash
pulumi destroy --yes
pulumi stack rm dev --yes
```

Removes all Docker containers and networks created by the stack.

## Stretch goals

- Add a second Pulumi stack (`staging`) with different port and replica counts using `pulumi.Config()`.
- Add a `check_names` test that asserts every container name starts with `c13-lab17-`.
- Write the same stack in TypeScript and compare the developer experience.
