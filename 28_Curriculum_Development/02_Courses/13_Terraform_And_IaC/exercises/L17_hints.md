# C13-L17 Pulumi - infrastructure in a general-purpose language: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: project setup</summary>

```bash
mkdir c13-lab17 && cd c13-lab17
pulumi login --local
pulumi new python --name brewbase-pulumi --stack dev
source venv/bin/activate
pip install pulumi-docker
```
Pulumi creates a `__main__.py` (the program), `Pulumi.yaml` (project config), `Pulumi.dev.yaml` (stack config) and a `venv`. The Docker provider is `pulumi_docker`.
</details>

<details>
<summary>Hint 2: defining resources in Python</summary>

```python
import pulumi
import pulumi_docker as docker

network = docker.Network("brewbase-net", name="c13-lab17-net")

web = docker.Container("web",
    image="brewbase/web:1.0.0",
    name="c13-lab17-web",
    networks_advanced=[docker.ContainerNetworksAdvancedArgs(name=network.name)],
    ports=[docker.ContainerPortArgs(internal=80, external=8080)],
)

pulumi.export("web_id", web.id)
```
Run `pulumi preview` to see the plan; `pulumi up` to apply.
</details>

<details>
<summary>Hint 3: component resource for reuse</summary>

A component extends `pulumi.ComponentResource`:
```python
class BrewbaseService(pulumi.ComponentResource):
    def __init__(self, name, image, network, opts=None):
        super().__init__("brewbase:index:Service", name, {}, opts)
        self.container = docker.Container(
            f"{name}-container",
            image=image, name=name,
            networks_advanced=[docker.ContainerNetworksAdvancedArgs(name=network.name)],
            opts=pulumi.ResourceOptions(parent=self)
        )
        self.register_outputs({"container_id": self.container.id})
```
Call it like `svc = BrewbaseService("orders-api", "brewbase/orders-api:1.0.0", network)`.
</details>

<details>
<summary>Hint 4: unit test with mocks</summary>

```python
import unittest, pulumi

class MyMocks(pulumi.runtime.Mocks):
    def new_resource(self, args):
        return [args.name + "_id", args.inputs]
    def call(self, args):
        return {}

pulumi.runtime.set_mocks(MyMocks())
import __main__  # import after setting mocks

class TestBrewbase(unittest.TestCase):
    @pulumi.runtime.test
    def test_web_name(self):
        def check_name(args):
            name, = args
            self.assertEqual(name, "c13-lab17-web")
        return pulumi.Output.all(__main__.web.name).apply(check_name)
```
Run with `python -m pytest tests/`.
</details>
