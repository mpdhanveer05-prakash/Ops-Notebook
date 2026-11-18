---
id: C13-L18
course: C13
module: C13-M6
title: Cloud-native IaC - CloudFormation, CDK and Bicep
level: intermediate
type: mixed
estimated_minutes: 120
prerequisites: [C13-L04, C16-L05, C16-L10]
environment: local
cost: "Free. cfn-lint, AWS CDK and Bicep CLI are free; cloud deployments would incur costs but the lab validates locally only."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Python 3.12+", "Node.js 22+", "AWS CLI v2 (optional)", "AWS CDK 2.170+", "cfn-lint 1.20+", "Bicep CLI 0.30+ (az bicep install)", "Azure CLI (optional)"]
diagrams: []
labs: [C13-LAB18]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Cloud-native IaC - CloudFormation, CDK and Bicep

## 1. Lesson introduction

Terraform and Pulumi work across multiple cloud providers, but each cloud also ships its own IaC tooling. AWS CloudFormation and the AWS CDK are AWS-native; Azure Bicep compiles to ARM (Azure Resource Manager) templates. These tools have one advantage that cross-cloud tools cannot match: **day-one support for every new cloud service**. When AWS launches a new feature, CloudFormation supports it immediately. When a team is locked into a single cloud, the native tool is often the simpler choice.

This lesson teaches you CloudFormation's template structure and advanced features (change sets, drift detection, StackSets), how the AWS CDK synthesises to CloudFormation using L1, L2 and L3 constructs, and how Bicep modules and what-if compare to their ARM template predecessors. You will translate a small network-and-VM design between HCL, CloudFormation and Bicep, and understand when to choose a native tool over Terraform or OpenTofu.

**The problem this lesson solves:** a new team member who comes from an AWS background knows CloudFormation but not Terraform. This lesson helps them understand how the tools relate and when each is the better choice.

## 2. Prerequisites

- [C13-L04](L04_Variables_Outputs_Locals_And_Expressions.md): IaC fundamentals — resource model, variables, outputs.
- C16-L05 (AWS networking fundamentals): VPCs, subnets, security groups.
- C16-L10 (Azure fundamentals): resource groups, VNets, NSGs.

**Self-check:**

1. What is a CloudFormation stack? (A collection of AWS resources managed as a unit from a template.)
2. What does `terraform plan` produce? (A preview of proposed changes.)
3. What is an ARM template? (Azure's native JSON format for describing infrastructure.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Describe CloudFormation stacks, change sets, drift detection and StackSets, and AWS CDK constructs that synthesise to them.
2. Describe Bicep modules, what-if, deployment scopes and Deployment Stacks, and their relation to ARM templates.
3. Translate a small network-and-VM design between HCL, CloudFormation and Bicep and lint each locally.
4. Explain when a cloud-native tool is the better choice than Terraform or OpenTofu.

## 4. Conceptual explanation

### 4.1 CloudFormation

A CloudFormation **template** is a YAML (or JSON) file that declares resources, parameters, outputs, and their relationships. A **stack** is a deployed instance of a template in an AWS account and region.

```yaml
# cloudformation/network.yaml
AWSTemplateFormatVersion: "2010-09-09"
Description: Brewbase network

Parameters:
  Environment:
    Type: String
    AllowedValues: [dev, staging, prod]

Resources:
  Vpc:
    Type: AWS::EC2::VPC
    Properties:
      CidrBlock: "10.0.0.0/16"
      Tags:
        - Key: Name
          Value: !Sub "${Environment}-brewbase-vpc"

Outputs:
  VpcId:
    Value: !Ref Vpc
    Export:
      Name: !Sub "${Environment}-VpcId"
```

**Key CloudFormation features:**

| Feature | Purpose |
|---|---|
| Change sets | Preview changes before applying (equivalent to `terraform plan`) |
| Drift detection | Identify resources that differ from the template |
| StackSets | Deploy a stack to multiple accounts and regions simultaneously |
| Intrinsic functions | `!Ref`, `!Sub`, `!GetAtt`, `!If`, `Fn::Join` |
| Nested stacks | Call another template as a resource (like a Terraform module) |

**Change sets:**
```bash
aws cloudformation create-change-set \
  --stack-name brewbase-network \
  --template-body file://network.yaml \
  --change-set-name my-change \
  --parameters ParameterKey=Environment,ParameterValue=dev

aws cloudformation describe-change-set \
  --stack-name brewbase-network \
  --change-set-name my-change
```

**Drift detection:**
```bash
aws cloudformation detect-stack-drift --stack-name brewbase-network
aws cloudformation describe-stack-drift-detection-status --stack-drift-detection-id <id>
```

### 4.2 AWS CDK

The AWS CDK (Cloud Development Kit) is a framework that generates CloudFormation templates from code. The final artefact is always a CloudFormation template; CDK adds constructs.

**Construct levels:**

| Level | Description | Example |
|---|---|---|
| L1 (Cfn) | Direct CloudFormation resource wrappers, 1-to-1 | `aws_ec2.CfnVPC` |
| L2 | High-level, opinionated, with defaults | `aws_ec2.Vpc` |
| L3 (Pattern) | Multi-resource patterns | `aws_ecs_patterns.ApplicationLoadBalancedFargateService` |

```python
# cdk/app.py
import aws_cdk as cdk
from aws_cdk import aws_ec2 as ec2

app = cdk.App()
stack = cdk.Stack(app, "BrewbaseNetwork",
    env=cdk.Environment(account="123456789012", region="eu-west-1"))

vpc = ec2.Vpc(stack, "Vpc",
    max_azs=2,
    nat_gateways=1,
    subnet_configuration=[
        ec2.SubnetConfiguration(
            name="Public",
            subnet_type=ec2.SubnetType.PUBLIC,
            cidr_mask=24
        ),
        ec2.SubnetConfiguration(
            name="Private",
            subnet_type=ec2.SubnetType.PRIVATE_WITH_EGRESS,
            cidr_mask=24
        ),
    ]
)

app.synth()
```

```bash
# Synthesise to CloudFormation
cdk synth
# Outputs CloudFormation JSON to cdk.out/

# Preview changes
cdk diff

# Deploy
cdk deploy
```

### 4.3 Bicep

Bicep is a domain-specific language (DSL) that compiles to ARM JSON templates. It is Microsoft's official replacement for hand-written ARM JSON.

```bicep
// bicep/network.bicep
@description('Environment name')
param environment string

@allowed(['dev', 'staging', 'prod'])
param environmentCheck string = environment

resource vnet 'Microsoft.Network/virtualNetworks@2024-01-01' = {
  name: '${environment}-brewbase-vnet'
  location: resourceGroup().location
  properties: {
    addressSpace: {
      addressPrefixes: ['10.0.0.0/16']
    }
  }
}

output vnetId string = vnet.id
```

**Key Bicep features:**

| Feature | Bicep command | Equivalent |
|---|---|---|
| Compile to ARM JSON | `bicep build network.bicep` | — |
| Validate | `az deployment group validate` | `terraform validate` |
| What-if | `az deployment group what-if` | `terraform plan` |
| Deploy | `az deployment group create` | `terraform apply` |
| Deployment Stacks | `az stack group create` | Terraform state management |

**Deployment Stacks** (Bicep 2024+) add managed lifecycle to ARM deployments: resources not in the template can be automatically deleted, unmanaged, or denied. This is closer to Terraform's state-driven lifecycle.

**Google Deployment Manager** was deprecated and replaced by **Infrastructure Manager** (Terraform-based). Azure Blueprints was retired; Deployment Stacks is the replacement.

### 4.4 When to choose a cloud-native tool

| Scenario | Recommendation |
|---|---|
| Single cloud, day-one feature support required | CloudFormation / CDK (AWS) or Bicep (Azure) |
| Multi-cloud | Terraform / OpenTofu / Pulumi |
| AWS team comfortable with Python/TypeScript | AWS CDK |
| Existing large ARM template investment | Bicep (gradual migration) |
| Compliance requires cloud-native audit trail | CloudFormation / Bicep (native service, no state file to manage) |
| Team already knows Terraform | Terraform for everything, cloud-native for edge cases |

**State-less (service-managed) vs state-file tools:**

CloudFormation and Bicep/ARM do not use a separate state file. The cloud service tracks the deployed resources internally. This eliminates state file corruption but means you cannot import externally created resources as easily as with Terraform.

### Key terms

| Term | Meaning |
|---|---|
| CloudFormation stack | A collection of AWS resources deployed from a single template |
| Change set | A preview of CloudFormation changes before execution |
| StackSets | Deploy a CloudFormation stack to multiple accounts/regions |
| AWS CDK | Framework generating CloudFormation from Python, TypeScript, etc. |
| `cdk synth` | Synthesises CDK code to CloudFormation JSON |
| Bicep | Microsoft DSL compiling to ARM JSON |
| ARM template | Azure Resource Manager JSON template |
| `az deployment what-if` | Bicep/ARM equivalent of `terraform plan` |
| Deployment Stacks | Azure feature for managed-lifecycle ARM deployments |
| cfn-lint | CloudFormation template linter |

## 5. Architecture and working principles

```mermaid
flowchart LR
    subgraph Author["Developer"]
        HCL["HCL (.tf)"]
        CDK["CDK Python (.py)"]
        BICEP["Bicep (.bicep)"]
    end

    subgraph Compile["Compile / synthesise"]
        TF["Terraform plan"]
        CFNJSON["CloudFormation JSON\n(cdk synth)"]
        ARMJSON["ARM JSON\n(bicep build)"]
    end

    subgraph Deploy["Cloud deployment"]
        TFSTATE["TF state file\n+ provider API"]
        CFNSTACK["CloudFormation stack\n(service-managed state)"]
        ARMDEPLOYMENT["ARM deployment\n(service-managed state)"]
    end

    HCL --> TF --> TFSTATE
    CDK --> CFNJSON --> CFNSTACK
    BICEP --> ARMJSON --> ARMDEPLOYMENT
```

## 6. Real-world engineering examples

**AWS-native startup:** a startup builds entirely on AWS and uses the CDK with TypeScript. L2 constructs for VPC, ECS and RDS handle most of their infrastructure. They use L3 patterns for load-balanced Fargate services. CDK deploys to CloudFormation, which tracks all resources. When a new AWS service launches, they use the L1 (CfnResource) wrapper immediately without waiting for Terraform provider support.

**Azure enterprise:** a large enterprise migrated 500 ARM templates to Bicep over 18 months. The migration was mechanical (using `az bicep decompile`); the main benefit was readability and IDE support. They use Deployment Stacks for new greenfield projects to get lifecycle management.

**Multi-cloud team:** a team uses Terraform for everything except a few AWS-specific services that required day-one support (AWS Verified Access, an early preview). Those specific resources use CloudFormation until the Terraform AWS provider adds support, then are imported.

## 7. Technical demonstration

### 7.1 Lint a CloudFormation template with cfn-lint

```bash
# Install cfn-lint
pip install cfn-lint

# Lint
cfn-lint cloudformation/network.yaml
```

Expected output:
```
W3002 Property Resources/Vpc/Properties/Tags is not of expected type
0 errors, 1 warning found in the template
```

### 7.2 Synthesise and diff with CDK

```bash
# Install AWS CDK
npm install -g aws-cdk
pip install aws-cdk-lib constructs

cd cdk/
cdk synth      # generates cdk.out/BrewbaseNetwork.template.json
cdk diff       # shows changes against deployed stack (requires AWS creds)
```

Expected `cdk synth` output (abbreviated):
```json
{
  "Resources": {
    "Vpc8378EB38": {
      "Type": "AWS::EC2::VPC",
      "Properties": {
        "CidrBlock": "10.0.0.0/16",
        ...
      }
    }
  }
}
```

### 7.3 Build and validate Bicep

```bash
# Install Bicep CLI via Azure CLI
az bicep install
az bicep version

# Compile Bicep to ARM JSON
az bicep build --file bicep/network.bicep
# Produces network.json

# Validate without deploying (requires Azure CLI login for real validation)
# For local syntax check:
az bicep build --file bicep/network.bicep && echo "Syntax OK"
```

### 7.4 Translate the same VPC design between HCL, CloudFormation and Bicep

**HCL (Terraform/OpenTofu):**
```hcl
resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"
  tags       = { Name = "${var.environment}-brewbase-vpc" }
}
output "vpc_id" { value = aws_vpc.main.id }
```

**CloudFormation (YAML):**
```yaml
Resources:
  Vpc:
    Type: AWS::EC2::VPC
    Properties:
      CidrBlock: "10.0.0.0/16"
      Tags: [{ Key: Name, Value: !Sub "${Environment}-brewbase-vpc" }]
Outputs:
  VpcId: { Value: !Ref Vpc }
```

**Bicep:**
```bicep
resource vnet 'Microsoft.Network/virtualNetworks@2024-01-01' = {
  name: '${environment}-brewbase-vnet'
  location: resourceGroup().location
  properties: { addressSpace: { addressPrefixes: ['10.0.0.0/16'] } }
}
output vnetId string = vnet.id
```

Note: VPC is an AWS concept; Azure uses VNet. The design intent (private network with CIDR) is the same.

## 8. Hands-on lab

**Lab C13-LAB18:** "One design, three languages"

Express the LAB11 network-and-VM design as a CloudFormation template, an AWS CDK app and a Bicep file. Validate them locally with `cfn-lint`, `cdk synth` and `az bicep build`. No cloud account is needed — validation and synthesis are local.

Follow the instructions in [labs/LAB18_One_Design_Three_Languages/README.md](../labs/LAB18_One_Design_Three_Languages/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `cfn-lint` returns `W3002` on a valid property | Rule is flagging a newer API version | Update cfn-lint to the latest version; the specs update with new AWS services |
| `cdk synth` produces no output | `app.synth()` missing at the end of `app.py` | Add `app.synth()` as the last line |
| `cdk diff` fails with `credentials` error | AWS credentials not configured | Run `aws configure` or export `AWS_PROFILE`; `cdk synth` works without credentials |
| `az bicep build` reports `BCP036: type mismatch` | Incorrect type annotation on a parameter or output | Check the `@allowed` decorator and parameter types match the resource property types |
| CloudFormation drift detected but no one made changes | A service (e.g., Auto Scaling) modified a resource | Investigate whether the modification is expected; update the template if it is |
| ARM deployment `what-if` returns empty when changes expected | Running against the wrong resource group or subscription | Verify `az account show` and `--resource-group` flag |
| Bicep compiles but ARM deployment fails | Resource API version is deprecated | Update the resource API version in the Bicep file |

## 10. Best practices

1. **Use Bicep instead of raw ARM JSON.** Bicep is the official Microsoft recommendation; ARM JSON is now a compilation target, not an authoring format.
2. **Use CDK L2 constructs over L1 (CfnResource) wherever available.** L2 constructs add sensible defaults and type safety.
3. **Always run `cfn-lint` and `cdk synth` in CI.** Both validate without cloud access.
4. **Use CloudFormation change sets before every update.** This is the native `terraform plan` equivalent; skip it and you are applying blindly.
5. **Use StackSets for multi-account deployments.** Manually deploying the same template to 20 accounts is error-prone and unauditable.
6. **Consider Terraform for multi-cloud workloads.** A single HCL configuration managing AWS, Azure and GCP resources is simpler than three separate cloud-native stacks.
7. **Track Google Deployment Manager end-of-support.** It was deprecated; migrate to Infrastructure Manager (which uses Terraform) or directly to Terraform/OpenTofu.

## 11. Knowledge check

1. What does `cdk synth` produce?
   - a) A Pulumi state file
   - b) A CloudFormation JSON template ✓
   - c) A Bicep file
   - d) An ARM deployment

2. Which CloudFormation feature is equivalent to `terraform plan`?
   - a) Drift detection
   - b) StackSets
   - c) Change sets ✓
   - d) Nested stacks

3. What is Bicep's relationship to ARM templates?
   - a) Bicep replaces ARM templates entirely
   - b) Bicep is a DSL that compiles to ARM JSON ✓
   - c) ARM templates compile to Bicep
   - d) Bicep and ARM templates are the same format

4. What is the main advantage of cloud-native IaC tools over Terraform?
   - a) They are easier to learn
   - b) They support multiple cloud providers
   - c) They support new cloud services on day one ✓
   - d) They use less memory

5. Which CDK construct level provides the most opinionated, highest-level abstractions?
   - a) L1 (Cfn)
   - b) L2
   - c) L3 (Pattern) ✓
   - d) L4

6. What does `az deployment group what-if` show?
   - a) The resources that exist in Azure
   - b) The proposed changes to an Azure resource group without applying them ✓
   - c) The diff between two Bicep files
   - d) The cost of a deployment

7. Azure Blueprints was retired. What replaced it?
   - a) ARM templates
   - b) Bicep modules
   - c) Deployment Stacks ✓
   - d) Policy as Code

## 12. Practical assignment

1. Write a CloudFormation template that creates a VPC, one public subnet, and an EC2 instance (or the equivalent design as a parameter-only template for local linting). Lint it with `cfn-lint`.
2. Write an equivalent AWS CDK app in Python. Run `cdk synth` to produce the CloudFormation template and compare it with your hand-written template.
3. Write an equivalent Bicep file for the Azure version (VNet, subnet, VM). Build and validate it with `az bicep build`.
4. Write a one-paragraph comparison of the three approaches: what was easiest to write, what was easiest to understand, what would you choose for a team new to IaC.

## 13. Lesson summary

CloudFormation, AWS CDK and Bicep are cloud-native IaC tools that trade multi-cloud support for day-one cloud feature coverage and tighter integration with cloud services. CloudFormation templates are deployed as stacks; change sets preview changes before applying. The AWS CDK synthesises Python, TypeScript or other code to CloudFormation using L1, L2 and L3 constructs. Bicep compiles to ARM JSON and is the official authoring format for Azure. All three tools are state-less from the user's perspective — the cloud service manages the deployed state. Cloud-native tools are the right choice when you are locked into one cloud and need same-day access to new features.

## 14. Further learning

- AWS CloudFormation documentation: [Template reference](https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/template-reference.html)
- AWS CDK documentation: [Getting started with Python](https://docs.aws.amazon.com/cdk/v2/guide/work-with-cdk-python.html)
- Bicep documentation: [Overview](https://learn.microsoft.com/en-us/azure/azure-resource-manager/bicep/overview)
- cfn-lint: [https://github.com/aws-cloudformation/cfn-lint](https://github.com/aws-cloudformation/cfn-lint)
- Azure Deployment Stacks: [https://learn.microsoft.com/en-us/azure/azure-resource-manager/bicep/deployment-stacks](https://learn.microsoft.com/en-us/azure/azure-resource-manager/bicep/deployment-stacks)
- Next lesson: [L19 - Choosing and migrating: Terraform, OpenTofu and the rest](L19_Choosing_And_Migrating_Terraform_OpenTofu_And_The_Rest.md)
