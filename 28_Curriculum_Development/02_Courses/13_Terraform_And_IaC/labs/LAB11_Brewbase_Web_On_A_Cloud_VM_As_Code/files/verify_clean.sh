#!/usr/bin/env bash
# Prints what is still tagged project=c13-lab11 and any running or pending instance. Exit 0 only when nothing billable remains.
# Needs the AWS CLI v2 and a logged-in profile (export AWS_PROFILE=... ; aws sso login). Region: AWS_REGION or eu-west-1.
set -euo pipefail
REGION="${AWS_REGION:-eu-west-1}"
FAIL=0
TAGGED=$(aws resourcegroupstaggingapi get-resources --region "$REGION" --tag-filters Key=project,Values=c13-lab11 \
  --query 'ResourceTagMappingList[].ResourceARN' --output text)
if [ -n "$TAGGED" ]; then echo "STILL TAGGED:"; echo "$TAGGED" | tr '\t' '\n'; FAIL=1; fi
LIVE=$(aws ec2 describe-instances --region "$REGION" --filters Name=tag:project,Values=c13-lab11 \
  Name=instance-state-name,Values=pending,running,stopping,stopped \
  --query 'Reservations[].Instances[].InstanceId' --output text)
if [ -n "$LIVE" ]; then echo "INSTANCES NOT TERMINATED: $LIVE"; FAIL=1; fi
VPCS=$(aws ec2 describe-vpcs --region "$REGION" --filters Name=tag:project,Values=c13-lab11 --query 'Vpcs[].VpcId' --output text)
if [ -n "$VPCS" ]; then echo "VPC STILL EXISTS: $VPCS"; FAIL=1; fi
NATS=$(aws ec2 describe-nat-gateways --region "$REGION" --filter Name=tag:project,Values=c13-lab11 Name=state,Values=pending,available \
  --query 'NatGateways[].NatGatewayId' --output text)
if [ -n "$NATS" ]; then echo "NAT GATEWAY STILL EXISTS: $NATS"; FAIL=1; fi
if [ "$FAIL" -eq 0 ]; then echo "CLEAN: nothing tagged project=c13-lab11 remains in $REGION"; fi
exit "$FAIL"
