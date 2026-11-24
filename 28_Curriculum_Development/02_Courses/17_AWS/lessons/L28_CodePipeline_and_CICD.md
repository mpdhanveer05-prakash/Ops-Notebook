---
id: C17-L28
title: "Encryption, secrets and threat detection"
course: C17
module: C17-M6
lesson_number: 28
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

AWS CodePipeline is a fully managed continuous delivery service that automates the build, test, and deploy phases of a release process. Combined with CodeBuild (managed build service) and CodeDeploy (automated deployment), CodePipeline provides an end-to-end CI/CD pipeline with no servers to manage.

For Brewbase, the pipeline triggers on every push to the `main` branch of a CodeCommit (or GitHub) repository, runs unit tests and a Docker build in CodeBuild, and then deploys the new container image to ECS Fargate using a blue/green deployment.

## 2. Prerequisites

- Completed C17-L21 (ECS Fargate — the deployment target)
- Completed C17-L10 (CloudWatch — build logs destination)

## 3. Learning objectives

- Describe the three-stage CodePipeline pattern: Source → Build → Deploy
- Configure a CodeBuild project to build a Docker image and push it to ECR
- Deploy to ECS Fargate using a CodeDeploy blue/green deployment
- Implement manual approval actions to gate production deployments

## 4. Conceptual explanation

### AWS Developer Tools overview

| Service | Role |
|---|---|
| CodeCommit | Managed Git repository (or use GitHub/Bitbucket via connections) |
| CodeBuild | Fully managed build service — runs `buildspec.yml` in a temporary container |
| CodeDeploy | Automated deployment to EC2, Lambda, or ECS |
| CodePipeline | Orchestrator — chains Source, Build, Test, Approve, Deploy stages |
| Artifact store | S3 bucket that holds pipeline artifacts between stages |

### CodeBuild buildspec.yml

The `buildspec.yml` defines the build commands run inside the CodeBuild container. For a Docker image build:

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
      - printf '[{"name":"%s","imageUri":"%s"}]' $CONTAINER_NAME $ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG > imagedefinitions.json
artifacts:
  files:
    - imagedefinitions.json
```

The `imagedefinitions.json` artifact tells CodeDeploy which container image to deploy.

### ECS blue/green deployment

CodeDeploy ECS blue/green works by:
1. Provisioning a new task set ("green") alongside the current one ("blue")
2. Shifting traffic from the ALB listener to the green task set
3. Waiting for the configured interval (default: 5 minutes)
4. Terminating the blue task set

If anything fails during (1)–(2), CodeDeploy automatically rolls back by shifting traffic back to blue.

```json
// AppSpec file for ECS blue/green deployment
{
  "version": 0.0,
  "Resources": [{
    "TargetService": {
      "Type": "AWS::ECS::Service",
      "Properties": {
        "TaskDefinition": "<TASK_DEFINITION>",
        "LoadBalancerInfo": {
          "ContainerName": "orders-api",
          "ContainerPort": 3000
        }
      }
    }
  }]
}
```

### Manual approval action

A Manual Approval action in a CodePipeline stage pauses the pipeline and sends an SNS notification. A human reviewer inspects the staging environment and approves or rejects. If rejected, the pipeline stops; if approved, the next stage runs. Use it to gate production deployments.

### Key terms

| Term | Definition |
|---|---|
| Pipeline | Ordered sequence of stages that release software changes |
| Stage | A logical group of actions (Source, Build, Deploy) |
| Action | A single task within a stage (e.g., CodeBuild, CodeDeploy, Manual Approval) |
| Artifact | A file or set of files passed between stages via S3 |
| buildspec.yml | Build commands file for CodeBuild, in the source repository root |
| imagedefinitions.json | CodeDeploy artifact that maps container names to ECR image URIs |

## 5. Architecture and working principles

```mermaid
%% C17-D12 — reference: ECS Fargate service topology showing CodePipeline deploying a new container image via blue/green
flowchart LR
    Dev["Developer\ngit push main"]
    Source["Source Stage\nCodeCommit / GitHub"]
    Build["Build Stage\nCodeBuild\nbuildspec.yml\nDocker build + ECR push"]
    Approve["Approve Stage\nManual Approval\nSNS notification"]
    Deploy["Deploy Stage\nCodeDeploy ECS\nblue/green swap"]
    ECS["ECS Fargate Service\nblue → green"]
    ECR["ECR\nimage:abc1234"]

    Dev --> Source
    Source -->|"source artifact"| Build
    Build -->|"imagedefinitions.json"| Approve
    Approve -->|"approved"| Deploy
    Build --> ECR
    Deploy --> ECS
```

## 6. Real-world engineering examples

**Zero-downtime Brewbase deploy**: a developer merges a PR to `main`. Within 20 seconds, CodePipeline triggers. CodeBuild pulls the source, builds the Docker image (tagged with the 7-character Git commit SHA), pushes it to ECR, and writes `imagedefinitions.json`. CodeDeploy ECS receives the artifact, creates a new task set with the new image, and shifts 100% of ALB traffic to the new task set over 5 minutes. If the ECS health checks fail during the green deployment, CodeDeploy automatically rolls back to blue. The whole pipeline takes about 8–12 minutes.

**Production gate**: the pipeline runs automatically for the staging environment after the Build stage. For production, a Manual Approval action triggers an SNS email to the QA lead. They review the staging environment, check the test report artifacts in S3, and click Approve in the CodePipeline console. The pipeline then deploys to production. If no approval arrives within 48 hours, the pipeline times out and the execution is marked as failed.

## 7. Technical demonstration

```bash
# 1. Create the CodeBuild project
aws codebuild create-project \
  --name brewbase-orders-api-build \
  --source '{"type":"CODECOMMIT","location":"https://git-codecommit.ap-south-1.amazonaws.com/v1/repos/brewbase"}' \
  --artifacts '{"type":"NO_ARTIFACTS"}' \
  --environment '{
    "type":"LINUX_CONTAINER",
    "computeType":"BUILD_GENERAL1_SMALL",
    "image":"aws/codebuild/standard:7.0",
    "privilegedMode":true,
    "environmentVariables":[
      {"name":"ECR_REGISTRY","value":"123456789012.dkr.ecr.ap-south-1.amazonaws.com"},
      {"name":"ECR_REPOSITORY","value":"brewbase/orders-api"},
      {"name":"CONTAINER_NAME","value":"orders-api"}
    ]
  }' \
  --service-role arn:aws:iam::123456789012:role/CodeBuildServiceRole \
  --profile brewbase-lab

# 2. Start a build manually to test
BUILD_ID=$(aws codebuild start-build \
  --project-name brewbase-orders-api-build \
  --query 'build.id' --output text \
  --profile brewbase-lab)

# 3. Monitor build status
aws codebuild batch-get-builds \
  --ids "$BUILD_ID" \
  --query 'builds[0].{Status:buildStatus,Phase:currentPhase,Duration:timeoutInMinutes}' \
  --profile brewbase-lab

# 4. Create CodePipeline
aws codepipeline create-pipeline \
  --cli-input-json file://pipeline.json \
  --profile brewbase-lab

# 5. Get pipeline execution status
aws codepipeline list-pipeline-executions \
  --pipeline-name brewbase-pipeline \
  --query 'pipelineExecutionSummaries[0].{Status:status,Trigger:trigger}' \
  --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB28 — Build a CI/CD pipeline for Brewbase orders-api](../labs/LAB28_CodePipeline_CICD/README.md) for the full instructions.

## 9. Common mistakes and troubleshooting
- **Missing ECR permissions in the CodeBuild IAM role**: the CodeBuild service role needs `ecr:GetAuthorizationToken`, `ecr:BatchCheckLayerAvailability`, `ecr:PutImage`, `ecr:InitiateLayerUpload`, `ecr:UploadLayerPart`, `ecr:CompleteLayerUpload` on the ECR repository. Without these, the Docker push fails with `no basic auth credentials`.
- **Not enabling privileged mode on the CodeBuild environment**: building Docker images inside CodeBuild requires Docker-in-Docker, which needs `privilegedMode: true` on the environment. Without it, `docker build` fails with `Cannot connect to the Docker daemon`.
- **Hardcoding image tags in task definitions**: always use the Git commit SHA as the image tag (passed via `imagedefinitions.json`), never `latest`. Using `latest` means CodeDeploy cannot distinguish which image to deploy and ECS may pull a cached layer instead of the new image.
- **Forgetting the appspec.yml for ECS blue/green**: CodeDeploy ECS blue/green requires an `appspec.yml` in the source artifact. Without it, the deploy action fails with `The AppSpec file is missing`.

## 10. Best practices

- **Use environment variables for configuration, not hardcoded values in buildspec.yml**: store ECR registry URL, container name, and cluster ARN in CodeBuild environment variables or Parameter Store. Keep the `buildspec.yml` generic and reusable across environments.
- **Tag images with the Git commit SHA, not `latest`**: this enables rollback by simply reverting the `imagedefinitions.json` to a previous commit SHA. `latest` tags make rollback ambiguous.
- **Store build artifacts in S3 for audit**: configure CodeBuild to upload the build log and test reports to S3. This provides a durable record of every build — useful for compliance audits and debugging flaky tests.
- **Use CodeStar Connections for GitHub/GitLab**: instead of storing SSH keys or personal access tokens, use CodeStar Connections (OAuth-based) to source from GitHub or GitLab. It is managed by AWS and does not require secret rotation.

## 11. Knowledge check

1. **What is the purpose of `imagedefinitions.json` in an ECS CodeDeploy deployment?**

<details><summary>Answer</summary>
`imagedefinitions.json` is an artifact produced by CodeBuild and consumed by CodeDeploy. It maps container names to the ECR image URI for the new deployment. Format: `[{"name": "orders-api", "imageUri": "123456789012.dkr.ecr.ap-south-1.amazonaws.com/brewbase/orders-api:abc1234"}]`. CodeDeploy reads this file from the pipeline artifact and uses it to create a new ECS task definition revision with the updated image URI.
</details>

2. **What CodeBuild environment setting is required to build Docker images inside CodeBuild?**

<details><summary>Answer</summary>
`privilegedMode: true` on the CodeBuild environment. This enables Docker-in-Docker by giving the CodeBuild container elevated permissions to run the Docker daemon. Without it, `docker build` and `docker push` fail because the Docker daemon is not accessible inside the container. Only use `privilegedMode: true` for projects that actually require Docker.
</details>

3. **How does CodeDeploy ECS blue/green ensure zero downtime?**

<details><summary>Answer</summary>
CodeDeploy creates a new "green" task set alongside the existing "blue" task set. It then shifts ALB traffic from the blue target group to the green target group. During the shift, both task sets are running and ECS health checks are monitored. If health checks fail during the shift, CodeDeploy automatically reverts traffic to blue. After the configured wait interval (e.g., 5 minutes), the blue task set is terminated. At no point does traffic go to a task set that has not passed health checks.
</details>

4. **What happens to a CodePipeline execution if a Manual Approval action is rejected?**

<details><summary>Answer</summary>
The pipeline execution is permanently stopped with a "Stopped" status. The rejection reason (a comment entered by the reviewer) is recorded in the pipeline execution history. No further stages in that execution run. To deploy again, the team must trigger a new pipeline execution (e.g., by pushing another commit or manually releasing a change). The rejected execution cannot be resumed.
</details>

5. **What AWS service does CodePipeline use to store artifacts between stages?**

<details><summary>Answer</summary>
S3. CodePipeline creates a dedicated S3 artifact bucket when the pipeline is created (or you can specify your own). Each stage's output artifacts are uploaded to this bucket as a ZIP file, encrypted with the pipeline's KMS key. The next stage downloads and extracts the artifact to access the files it needs (e.g., `imagedefinitions.json` from the Build stage passed to the Deploy stage).
</details>

6. **How do you source a CodePipeline from GitHub instead of CodeCommit?**

<details><summary>Answer</summary>
Use a CodeStar Connection. Create a connection (`aws codestar-connections create-connection --provider-type GitHub`), then authorize it in the console (OAuth). Reference the connection ARN in the pipeline source action configuration with `ConnectionArn` and `FullRepositoryId` (owner/repo) and `BranchName`. CodePipeline then polls (or uses a webhook) for changes to that GitHub branch. This avoids storing SSH keys or personal access tokens.
</details>

7. **What IAM entity is required for CodeBuild to push images to ECR?**

<details><summary>Answer</summary>
A CodeBuild service role (IAM role with `codebuild.amazonaws.com` as the trust principal). The role must have: (1) `ecr:GetAuthorizationToken` on `*` (to get the Docker login token); (2) ECR permissions (`BatchCheckLayerAvailability`, `PutImage`, `InitiateLayerUpload`, `UploadLayerPart`, `CompleteLayerUpload`) on the specific ECR repository ARN. It also needs `logs:CreateLogGroup`, `logs:CreateLogStream`, `logs:PutLogEvents` to write build logs to CloudWatch.
</details>

8. **What is the difference between CodeDeploy in-place and blue/green deployment for ECS?**

<details><summary>Answer</summary>
ECS does not support CodeDeploy in-place (in-place is for EC2). For ECS, CodeDeploy offers rolling updates (ECS's native rolling update — no CodeDeploy needed) and blue/green (CodeDeploy ECS blue/green). Blue/green creates a new task set alongside the current one and shifts traffic at the ALB level, enabling instant rollback by shifting traffic back. Rolling updates replace tasks one at a time within the same task set, with no instant rollback capability at the ALB level. Blue/green has zero downtime and instant rollback; rolling has minimal downtime and slower rollback.
</details>

## 12. Practical assignment

1. Create a CodeBuild project for the Brewbase orders-api with Docker build and ECR push
2. Write a `buildspec.yml` that builds the Docker image tagged with `$CODEBUILD_RESOLVED_SOURCE_VERSION` and outputs `imagedefinitions.json`
3. Create a CodePipeline with Source (CodeCommit/GitHub), Build (CodeBuild), and Deploy (ECS Fargate) stages
4. Add a Manual Approval action between Build and Deploy
5. Trigger the pipeline and trace its execution through each stage

## 13. Lesson summary

- CodePipeline chains Source → Build → Approve → Deploy; each stage passes artifacts via S3
- CodeBuild needs `privilegedMode: true` for Docker builds; tag images with Git commit SHA not `latest`
- `imagedefinitions.json` from CodeBuild maps container names to ECR image URIs for CodeDeploy
- ECS blue/green (CodeDeploy) provisions a green task set, shifts ALB traffic, waits, then terminates blue — with automatic rollback if health checks fail
- Manual Approval pauses the pipeline and sends SNS notification; rejection stops the execution permanently

## 14. Further learning

- [AWS CodePipeline User Guide](https://docs.aws.amazon.com/codepipeline/latest/userguide/)
- [AWS CodeBuild User Guide](https://docs.aws.amazon.com/codebuild/latest/userguide/)
- [CodeDeploy ECS blue/green](https://docs.aws.amazon.com/codedeploy/latest/userguide/deployments-create-ecs-console.html)
- [CodeStar Connections](https://docs.aws.amazon.com/dtconsole/latest/userguide/welcome-connections.html)
