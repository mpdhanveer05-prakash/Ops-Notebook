# L28 Knowledge Check — Answers

**C17-L28 — CodePipeline and CI/CD**

---

**Q1.** `imagedefinitions.json` maps container names to ECR image URIs. Format: `[{"name":"orders-api","imageUri":"...ecr.../brewbase/orders-api:abc1234"}]`. CodeDeploy reads this from the pipeline artifact to create a new ECS task definition revision with the updated image.

**Q2.** `privilegedMode: true` on the CodeBuild environment. This enables Docker-in-Docker so that the Docker daemon runs inside the CodeBuild container. Without it, `docker build` and `docker push` fail.

**Q3.** CodeDeploy creates a new "green" task set alongside the existing "blue" task set. It shifts ALB traffic from the blue target group to the green target group while monitoring ECS health checks. If checks fail during the shift, traffic automatically reverts to blue. After the configured wait interval, the blue task set is terminated. Traffic never goes to a task set that has not passed health checks.

**Q4.** The execution is permanently stopped with "Stopped" status. The rejection reason is recorded. No further stages run. A new pipeline execution must be triggered to try again (the rejected execution cannot be resumed).

**Q5.** S3. CodePipeline creates a dedicated S3 artifact bucket. Each stage's output is uploaded as an encrypted ZIP file. The next stage downloads and extracts it.

**Q6.** Use a CodeStar Connection (OAuth-based). Create the connection with `--provider-type GitHub`, authorize in the console. Reference the connection ARN in the pipeline source action with `ConnectionArn`, `FullRepositoryId`, and `BranchName`. No SSH keys or tokens to manage.

**Q7.** A CodeBuild service role (trust: `codebuild.amazonaws.com`) with: `ecr:GetAuthorizationToken` on `*`; `ecr:BatchCheckLayerAvailability`, `ecr:PutImage`, `ecr:InitiateLayerUpload`, `ecr:UploadLayerPart`, `ecr:CompleteLayerUpload` on the ECR repository; plus CloudWatch Logs permissions for build output.

**Q8.** ECS in-place does not exist in CodeDeploy — ECS uses rolling updates (native ECS) or blue/green (CodeDeploy). Blue/green creates a new task set, shifts ALB traffic, enables instant rollback by re-shifting to blue. Rolling replaces tasks one at a time within the same task set with no instant ALB-level rollback.
