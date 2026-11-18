# C13-LAB18 One design, three languages

> Lesson: [C13-L18 Cloud-native IaC - CloudFormation, CDK and Bicep](../../lessons/L18_Cloud_Native_IaC_CloudFormation_CDK_And_Bicep.md) · Tier: `local` · Cost: free (local synth and lint only) · About 40 minutes · Status: draft, not yet run end to end

## Objective

Express the LAB11 network-and-VM design as a CloudFormation template, an AWS CDK app (Python) and a Bicep file. Validate all three locally with `cfn-lint`, `cdk synth` and `bicep build`. Compare them in a table with the HCL version from LAB11. Optional stretch: deploy one with a change set or what-if, then delete it.

## Environment and cost

Ubuntu 24.04 (VM, WSL2 or native). Python 3.12+, Node.js 22+. No cloud account needed for the core lab (local validation only). Optional stretch requires an AWS or Azure account; free-tier resources only, must be deleted the same day.

## Prerequisites

Sections 1 to 7 of C13-L18. The LAB11 configuration or equivalent (a VPC/VNet, subnet, security group and VM).

## Tools and versions

```
cfn-lint --version    # 1.20+
cdk --version         # 2.170+
az bicep version      # 0.30+
node --version        # 22+
python --version      # 3.12+
```

Install Bicep CLI: `az bicep install` (requires Azure CLI) or download the standalone binary.

## What you will build

```
c13-lab18/
  cloudformation/
    brewbase.yaml      CloudFormation template (VPC, subnet, SG, EC2 instance)
  cdk/
    app.py             CDK app entry point
    brewbase_stack.py  Stack class (Vpc, SecurityGroup, Instance)
    cdk.json           app configuration
    requirements.txt
  bicep/
    brewbase.bicep     VNet, subnet, NSG, VM
    brewbase.bicepparam parameters file
  comparison.md        YOU WRITE four-way comparison table (HCL, CFn, CDK, Bicep)
```

## Steps

1. Write `cloudformation/brewbase.yaml`. Use `cfn-lint brewbase.yaml` to validate.
   ```bash
   cfn-lint cloudformation/brewbase.yaml
   ```
2. Set up the CDK app.
   ```bash
   mkdir cdk && cd cdk
   cdk init app --language python
   source .venv/bin/activate && pip install aws-cdk-lib constructs
   # Write brewbase_stack.py with Vpc, SecurityGroup, Instance constructs
   cdk synth    # produces CloudFormation JSON in cdk.out/
   cd ..
   ```
3. Write `bicep/brewbase.bicep` and validate.
   ```bash
   az bicep build --file bicep/brewbase.bicep
   # bicep/brewbase.json is produced
   ```
4. Write `comparison.md` comparing HCL, CloudFormation, CDK and Bicep on at least five dimensions.

## Validation

```bash
cfn-lint cloudformation/brewbase.yaml  # exit 0
cd cdk && cdk synth > /dev/null        # exit 0
az bicep build --file ../bicep/brewbase.bicep  # exit 0
test -f comparison.md                  # file exists
```

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `cfn-lint: command not found` | Not installed | `pip install cfn-lint==1.20.*` |
| `cdk: command not found` | CDK CLI not installed | `npm install -g aws-cdk` |
| `az bicep: command not found` | Azure CLI or Bicep not installed | `az bicep install` or download standalone binary |
| `cdk synth` fails with credential error | CDK tries to resolve context from AWS | Set `AWS_DEFAULT_REGION` and pass `--no-lookups` |
| `cfn-lint` reports unknown AMI | AMI ID is a placeholder | Use `!Sub '{{resolve:ssm:/aws/service/ami-amazon-linux-latest/amzn2-ami-hvm-x86_64-gp2}}'` or accept the warning |

## Cleanup

No cloud resources are created in the core lab. If you completed the stretch deploy:
```bash
# CloudFormation: delete the stack
aws cloudformation delete-stack --stack-name brewbase-lab18

# Bicep: delete the resource group
az group delete --name rg-brewbase-lab18 --yes --no-wait
```

## Stretch goals

- Deploy the CloudFormation template with a change set: `aws cloudformation create-change-set ... && aws cloudformation execute-change-set ...`.
- Run `az deployment group create --what-if --template-file bicep/brewbase.bicep` and compare the what-if output to `terraform plan`.
- Add a CloudFormation StackSet to deploy to a second region.
