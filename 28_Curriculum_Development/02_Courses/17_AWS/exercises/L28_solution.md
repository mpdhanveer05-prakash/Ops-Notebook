# L28 Practical Assignment — Solution

**C17-L28 — CodePipeline and CI/CD**

---

## Task 1–2: CodeBuild project and buildspec.yml

**buildspec.yml** (place in repository root):

```yaml
version: 0.2
phases:
  pre_build:
    commands:
      - aws ecr get-login-password --region $AWS_REGION | docker login --username AWS --password-stdin $ECR_REGISTRY
      - IMAGE_TAG=$(echo $CODEBUILD_RESOLVED_SOURCE_VERSION | cut -c 1-7)
      - echo "Building image tag $IMAGE_TAG"
  build:
    commands:
      - docker build -t $ECR_REPOSITORY:$IMAGE_TAG .
      - docker tag $ECR_REPOSITORY:$IMAGE_TAG $ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG
  post_build:
    commands:
      - docker push $ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG
      - printf '[{"name":"%s","imageUri":"%s/%s:%s"}]' "$CONTAINER_NAME" "$ECR_REGISTRY" "$ECR_REPOSITORY" "$IMAGE_TAG" > imagedefinitions.json
      - echo "Image: $ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG"
artifacts:
  files:
    - imagedefinitions.json
```

**Create CodeBuild project:**

```bash
aws codebuild create-project \
  --name brewbase-orders-api-build \
  --source '{"type":"CODECOMMIT","location":"https://git-codecommit.ap-south-1.amazonaws.com/v1/repos/brewbase","buildspec":"buildspec.yml"}' \
  --artifacts '{"type":"S3","location":"brewbase-pipeline-artifacts","packaging":"ZIP"}' \
  --environment '{
    "type":"LINUX_CONTAINER",
    "computeType":"BUILD_GENERAL1_SMALL",
    "image":"aws/codebuild/standard:7.0",
    "privilegedMode":true,
    "environmentVariables":[
      {"name":"ECR_REGISTRY","value":"'"$ACCOUNT_ID"'.dkr.ecr.ap-south-1.amazonaws.com","type":"PLAINTEXT"},
      {"name":"ECR_REPOSITORY","value":"brewbase/orders-api","type":"PLAINTEXT"},
      {"name":"CONTAINER_NAME","value":"orders-api","type":"PLAINTEXT"},
      {"name":"AWS_REGION","value":"ap-south-1","type":"PLAINTEXT"}
    ]
  }' \
  --service-role arn:aws:iam::$ACCOUNT_ID:role/BrewbaseCodeBuildRole \
  --logs-config '{"cloudWatchLogs":{"status":"ENABLED","groupName":"/aws/codebuild/brewbase-orders-api","streamName":"build"}}' \
  --profile brewbase-lab
```

---

## Task 3: Create CodePipeline with Source, Build, Deploy, and Manual Approval

**pipeline.json:**

```json
{
  "pipeline": {
    "name": "brewbase-pipeline",
    "roleArn": "arn:aws:iam::ACCOUNT_ID:role/BrewbaseCodePipelineRole",
    "artifactStore": {
      "type": "S3",
      "location": "brewbase-pipeline-artifacts"
    },
    "stages": [
      {
        "name": "Source",
        "actions": [{
          "name": "Source",
          "actionTypeId": {"category":"Source","owner":"AWS","provider":"CodeCommit","version":"1"},
          "configuration": {
            "RepositoryName": "brewbase",
            "BranchName": "main",
            "PollForSourceChanges": "false"
          },
          "outputArtifacts": [{"name": "SourceArtifact"}]
        }]
      },
      {
        "name": "Build",
        "actions": [{
          "name": "DockerBuildAndPush",
          "actionTypeId": {"category":"Build","owner":"AWS","provider":"CodeBuild","version":"1"},
          "configuration": {"ProjectName": "brewbase-orders-api-build"},
          "inputArtifacts": [{"name": "SourceArtifact"}],
          "outputArtifacts": [{"name": "BuildArtifact"}]
        }]
      },
      {
        "name": "Approve",
        "actions": [{
          "name": "ManualApproval",
          "actionTypeId": {"category":"Approval","owner":"AWS","provider":"Manual","version":"1"},
          "configuration": {
            "NotificationArn": "arn:aws:sns:ap-south-1:ACCOUNT_ID:brewbase-deploy-approval",
            "CustomData": "Review staging before deploying to production"
          }
        }]
      },
      {
        "name": "Deploy",
        "actions": [{
          "name": "DeployToECS",
          "actionTypeId": {"category":"Deploy","owner":"AWS","provider":"ECS","version":"1"},
          "configuration": {
            "ClusterName": "brewbase-cluster",
            "ServiceName": "orders-api-service",
            "FileName": "imagedefinitions.json"
          },
          "inputArtifacts": [{"name": "BuildArtifact"}]
        }]
      }
    ]
  }
}
```

```bash
aws codepipeline create-pipeline \
  --cli-input-json file://pipeline.json \
  --profile brewbase-lab
```

---

## Task 5: Trigger and trace pipeline execution

```bash
# Trigger manually (or push a commit)
aws codepipeline start-pipeline-execution \
  --name brewbase-pipeline \
  --profile brewbase-lab

# List recent executions
aws codepipeline list-pipeline-executions \
  --pipeline-name brewbase-pipeline \
  --query 'pipelineExecutionSummaries[0:3].{Status:status,StartTime:startTime,Trigger:trigger}' \
  --profile brewbase-lab

# Get current state of all stages
aws codepipeline get-pipeline-state \
  --name brewbase-pipeline \
  --query 'stageStates[*].{Stage:stageName,Status:latestExecution.status,Action:actionStates[0].actionName}' \
  --output table \
  --profile brewbase-lab
```
