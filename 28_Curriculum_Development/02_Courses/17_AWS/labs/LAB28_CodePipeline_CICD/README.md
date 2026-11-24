# LAB28 — Build a CI/CD Pipeline for Brewbase orders-api

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** CodeBuild build minutes: ~$0.005. S3: negligible. No EC2 charges. Total ≈ $0.01.  
**Estimated time:** ~90 minutes  
**broken_start:** false

## Objective

Create a CodeBuild project, write a `buildspec.yml` that builds and pushes a Docker image to ECR, and assemble a CodePipeline with Source, Build, Manual Approval, and Deploy stages that deploys to ECS Fargate.

## Prerequisites

- ECS cluster `brewbase-cluster` and service `orders-api-service` from LAB21
- ECR repository `brewbase/orders-api` from LAB21
- CodeCommit repository `brewbase` (or GitHub connection)
- `brewbase-lab` CLI profile

## Steps

### Part A: Create IAM roles

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)

# CodeBuild service role
aws iam create-role \
  --role-name BrewbaseCodeBuildRole \
  --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"codebuild.amazonaws.com"},"Action":"sts:AssumeRole"}]}' \
  --profile brewbase-lab

aws iam attach-role-policy \
  --role-name BrewbaseCodeBuildRole \
  --policy-arn arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPowerUser \
  --profile brewbase-lab

aws iam attach-role-policy \
  --role-name BrewbaseCodeBuildRole \
  --policy-arn arn:aws:iam::aws:policy/CloudWatchLogsFullAccess \
  --profile brewbase-lab

# CodePipeline service role
aws iam create-role \
  --role-name BrewbaseCodePipelineRole \
  --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"codepipeline.amazonaws.com"},"Action":"sts:AssumeRole"}]}' \
  --profile brewbase-lab

aws iam attach-role-policy \
  --role-name BrewbaseCodePipelineRole \
  --policy-arn arn:aws:iam::aws:policy/AWSCodePipeline_FullAccess \
  --profile brewbase-lab
```

### Part B: Create S3 artifact bucket

```bash
aws s3 mb s3://brewbase-pipeline-artifacts-$ACCOUNT_ID \
  --region ap-south-1 \
  --profile brewbase-lab

aws s3api put-bucket-versioning \
  --bucket brewbase-pipeline-artifacts-$ACCOUNT_ID \
  --versioning-configuration Status=Enabled \
  --profile brewbase-lab
```

### Part C: Add buildspec.yml to the repository

Create `buildspec.yml` in the root of your CodeCommit/GitHub repository:

```yaml
version: 0.2
phases:
  pre_build:
    commands:
      - aws ecr get-login-password --region $AWS_REGION | docker login --username AWS --password-stdin $ECR_REGISTRY
      - IMAGE_TAG=$(echo $CODEBUILD_RESOLVED_SOURCE_VERSION | cut -c 1-7)
  build:
    commands:
      - docker build -t $ECR_REPOSITORY:$IMAGE_TAG .
      - docker tag $ECR_REPOSITORY:$IMAGE_TAG $ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG
  post_build:
    commands:
      - docker push $ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG
      - printf '[{"name":"%s","imageUri":"%s/%s:%s"}]' "$CONTAINER_NAME" "$ECR_REGISTRY" "$ECR_REPOSITORY" "$IMAGE_TAG" > imagedefinitions.json
artifacts:
  files:
    - imagedefinitions.json
```

Commit and push this file.

### Part D: Create CodeBuild project

```bash
aws codebuild create-project \
  --name brewbase-orders-api-build \
  --source '{"type":"CODECOMMIT","location":"https://git-codecommit.ap-south-1.amazonaws.com/v1/repos/brewbase"}' \
  --artifacts '{"type":"NO_ARTIFACTS"}' \
  --environment "{
    \"type\":\"LINUX_CONTAINER\",
    \"computeType\":\"BUILD_GENERAL1_SMALL\",
    \"image\":\"aws/codebuild/standard:7.0\",
    \"privilegedMode\":true,
    \"environmentVariables\":[
      {\"name\":\"ECR_REGISTRY\",\"value\":\"$ACCOUNT_ID.dkr.ecr.ap-south-1.amazonaws.com\"},
      {\"name\":\"ECR_REPOSITORY\",\"value\":\"brewbase/orders-api\"},
      {\"name\":\"CONTAINER_NAME\",\"value\":\"orders-api\"},
      {\"name\":\"AWS_REGION\",\"value\":\"ap-south-1\"}
    ]
  }" \
  --service-role "arn:aws:iam::$ACCOUNT_ID:role/BrewbaseCodeBuildRole" \
  --logs-config '{"cloudWatchLogs":{"status":"ENABLED","groupName":"/aws/codebuild/brewbase-orders-api"}}' \
  --profile brewbase-lab
```

### Part E: Test CodeBuild manually

```bash
BUILD_ID=$(aws codebuild start-build \
  --project-name brewbase-orders-api-build \
  --query 'build.id' --output text \
  --profile brewbase-lab)

echo "Build ID: $BUILD_ID"

# Poll until complete (typically 3-5 minutes)
while true; do
  STATUS=$(aws codebuild batch-get-builds --ids "$BUILD_ID" \
    --query 'builds[0].buildStatus' --output text --profile brewbase-lab)
  echo "Status: $STATUS"
  [ "$STATUS" != "IN_PROGRESS" ] && break
  sleep 30
done
```

### Part F: Create CodePipeline

```bash
# Create SNS topic for approval notifications
SNS_ARN=$(aws sns create-topic --name brewbase-deploy-approval \
  --query 'TopicArn' --output text --profile brewbase-lab)

# Create the pipeline (using the pipeline.json from the solution file)
# Replace ACCOUNT_ID in pipeline.json first, then:
aws codepipeline create-pipeline \
  --cli-input-json file://pipeline.json \
  --profile brewbase-lab

# Check pipeline state
aws codepipeline get-pipeline-state \
  --name brewbase-pipeline \
  --query 'stageStates[*].{Stage:stageName,Status:latestExecution.status}' \
  --output table \
  --profile brewbase-lab
```

## Validation

Success criteria:
- `start-build` on `brewbase-orders-api-build` completes with status `SUCCEEDED`
- `imagedefinitions.json` artifact exists in the S3 artifact bucket
- CodePipeline `brewbase-pipeline` transitions through Source → Build → waiting at Approve

## Cleanup

```bash
aws codepipeline delete-pipeline --name brewbase-pipeline --profile brewbase-lab
aws codebuild delete-project --name brewbase-orders-api-build --profile brewbase-lab
aws sns delete-topic --topic-arn $SNS_ARN --profile brewbase-lab
aws s3 rm s3://brewbase-pipeline-artifacts-$ACCOUNT_ID --recursive --profile brewbase-lab
aws s3 rb s3://brewbase-pipeline-artifacts-$ACCOUNT_ID --profile brewbase-lab
aws iam detach-role-policy --role-name BrewbaseCodeBuildRole --policy-arn arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPowerUser --profile brewbase-lab
aws iam detach-role-policy --role-name BrewbaseCodeBuildRole --policy-arn arn:aws:iam::aws:policy/CloudWatchLogsFullAccess --profile brewbase-lab
aws iam delete-role --role-name BrewbaseCodeBuildRole --profile brewbase-lab
aws iam detach-role-policy --role-name BrewbaseCodePipelineRole --policy-arn arn:aws:iam::aws:policy/AWSCodePipeline_FullAccess --profile brewbase-lab
aws iam delete-role --role-name BrewbaseCodePipelineRole --profile brewbase-lab
echo "Cleanup complete"
```
