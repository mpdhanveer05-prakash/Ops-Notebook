# C13-L18 Cloud-native IaC - CloudFormation, CDK and Bicep: reference solution and marking notes

The reference code is in `labs/LAB18_One_Design_Three_Languages/`; `solution.sh` validates all three. This solution covers the broader practical assignment.

## Design: network and VM (LAB11 equivalent)

A virtual network with one public subnet and a single VM (EC2 / Azure VM / GCE), plus a security group and SSH key pair.

## 1. CloudFormation template (brewbase.yaml)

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
      EnableDnsSupport: true
      Tags:
        - Key: Name
          Value: !Sub brewbase-${Env}-vpc

  PublicSubnet:
    Type: AWS::EC2::Subnet
    Properties:
      VpcId: !Ref VPC
      CidrBlock: 10.0.1.0/24
      MapPublicIpOnLaunch: true
      Tags:
        - Key: Name
          Value: !Sub brewbase-${Env}-public

  SecurityGroup:
    Type: AWS::EC2::SecurityGroup
    Properties:
      GroupDescription: Brewbase web
      VpcId: !Ref VPC
      SecurityGroupIngress:
        - IpProtocol: tcp
          FromPort: 8080
          ToPort: 8080
          CidrIp: 0.0.0.0/0

  Instance:
    Type: AWS::EC2::Instance
    Properties:
      ImageId: ami-0abcdef1234567890   # replace with current AMI
      InstanceType: t3.micro
      SubnetId: !Ref PublicSubnet
      SecurityGroupIds:
        - !Ref SecurityGroup
      UserData:
        Fn::Base64: !Sub |
          #!/bin/bash
          docker run -d -p 8080:8080 brewbase/web:1.0.0

Outputs:
  InstanceIP:
    Value: !GetAtt Instance.PublicIp
```

Validate: `cfn-lint brewbase.yaml`

## 2. AWS CDK app (Python)

```python
from aws_cdk import Stack, aws_ec2 as ec2, CfnOutput
from constructs import Construct

class BrewbaseStack(Stack):
    def __init__(self, scope: Construct, id: str, env_name: str = "dev", **kwargs):
        super().__init__(scope, id, **kwargs)

        vpc = ec2.Vpc(self, "Vpc",
            max_azs=1,
            subnet_configuration=[ec2.SubnetConfiguration(
                name="Public", subnet_type=ec2.SubnetType.PUBLIC, cidr_mask=24
            )],
        )

        sg = ec2.SecurityGroup(self, "Sg", vpc=vpc, description="Brewbase web")
        sg.add_ingress_rule(ec2.Peer.any_ipv4(), ec2.Port.tcp(8080), "HTTP")

        instance = ec2.Instance(self, "Instance",
            vpc=vpc, instance_type=ec2.InstanceType("t3.micro"),
            machine_image=ec2.MachineImage.latest_amazon_linux2(),
            security_group=sg,
            user_data=ec2.UserData.custom(
                "#!/bin/bash\ndocker run -d -p 8080:8080 brewbase/web:1.0.0"
            ),
        )

        CfnOutput(self, "InstanceIP", value=instance.instance_public_ip)
```

Validate: `cdk synth`

## 3. Bicep file (brewbase.bicep)

```bicep
param location string = resourceGroup().location
param env string = 'dev'

resource vnet 'Microsoft.Network/virtualNetworks@2024-01-01' = {
  name: 'brewbase-${env}-vnet'
  location: location
  properties: {
    addressSpace: { addressPrefixes: ['10.0.0.0/16'] }
    subnets: [{
      name: 'public'
      properties: { addressPrefix: '10.0.1.0/24' }
    }]
  }
}

resource nsg 'Microsoft.Network/networkSecurityGroups@2024-01-01' = {
  name: 'brewbase-${env}-nsg'
  location: location
  properties: {
    securityRules: [{
      name: 'Allow8080'
      properties: {
        priority: 100, direction: 'Inbound', access: 'Allow'
        protocol: 'Tcp', sourcePortRange: '*'
        destinationPortRange: '8080', sourceAddressPrefix: '*'
        destinationAddressPrefix: '*'
      }
    }]
  }
}
```

Validate: `az bicep build --file brewbase.bicep`

## Comparison table

| Dimension | Terraform HCL | CloudFormation | CDK (Python) | Bicep |
|---|---|---|---|---|
| Cloud scope | Multi-cloud | AWS only | AWS only | Azure only |
| State management | State file (self-managed) | Service-managed | Service-managed | Service-managed |
| Language | HCL (DSL) | YAML/JSON | Python/TypeScript | Bicep DSL |
| Change preview | `terraform plan` | Change set | `cdk diff` | `az deployment what-if` |
| Day-one new services | Days/weeks lag | Immediate | Immediate | Immediate |
| Local validation | `terraform validate` | `cfn-lint` | `cdk synth` | `bicep build` |
| Testing | `.tftest.hcl` | TaskCat | CDK assertions | Bicep test framework |

## Marking notes

| Criterion | Evidence |
|---|---|
| All three validate with no errors | `cfn-lint`, `cdk synth`, `bicep build` each exit 0 |
| Same design expressed consistently | VPC/VNet, subnet, SG/NSG, VM in all three |
| Comparison table present | Table with at least 5 dimensions |
| Tags or naming applied | Environment label in resource names or tags |
| Optional stretch: change set or what-if run | Output recorded |

Common errors: using an outdated CloudFormation resource type schema (cfn-lint flags this); forgetting `cdk bootstrap` before `cdk deploy`; using ARM JSON directly instead of Bicep.
