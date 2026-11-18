# C13-L18 Cloud-native IaC - CloudFormation, CDK and Bicep: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: writing the CloudFormation template</summary>

Start with the minimum structure:
```yaml
AWSTemplateFormatVersion: '2010-09-09'
Description: Brewbase network and VM
Parameters:
  Env:
    Type: String
    Default: dev
Resources:
  VPC:
    Type: AWS::EC2::VPC
    Properties:
      CidrBlock: 10.0.0.0/16
      Tags:
        - Key: Name
          Value: !Sub brewbase-${Env}-vpc
```
Use `cfn-lint template.yaml` to validate. `!Sub`, `!Ref`, and `!GetAtt` are the main intrinsic functions to know.
</details>

<details>
<summary>Hint 2: writing the CDK app (Python)</summary>

```bash
mkdir c13-lab18-cdk && cd c13-lab18-cdk
cdk init app --language python
source .venv/bin/activate
pip install aws-cdk-lib constructs
```
In `c13_lab18_cdk/c13_lab18_cdk_stack.py`:
```python
from aws_cdk import Stack, aws_ec2 as ec2
from constructs import Construct

class BrewbaseStack(Stack):
    def __init__(self, scope, construct_id, **kwargs):
        super().__init__(scope, construct_id, **kwargs)
        vpc = ec2.Vpc(self, "BrewbaseVpc", max_azs=2)
```
Run `cdk synth` to produce a CloudFormation template. Compare it with your hand-written template.
</details>

<details>
<summary>Hint 3: writing the Bicep file</summary>

```bicep
param location string = resourceGroup().location
param env string = 'dev'

resource vnet 'Microsoft.Network/virtualNetworks@2024-01-01' = {
  name: 'brewbase-${env}-vnet'
  location: location
  properties: {
    addressSpace: { addressPrefixes: ['10.0.0.0/16'] }
  }
}
```
Validate with `az bicep build --file main.bicep` (outputs `main.json`) and `az bicep lint --file main.bicep`.
</details>

<details>
<summary>Hint 4: writing the comparison table</summary>

Compare on these dimensions: state management (server vs file), language (YAML/JSON vs TypeScript/Python vs Bicep), cloud scope (single-cloud vs multi-cloud), day-one service support, local validation tooling, and change preview mechanism. Add one column for Terraform/HCL from LAB11 for a four-way comparison.
</details>
