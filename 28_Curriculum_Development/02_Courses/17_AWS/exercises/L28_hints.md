# L28 Knowledge Check — Hints

**C17-L28 — CodePipeline and CI/CD**

---

**Q1.** CodeDeploy needs to know *which image* to deploy to the ECS service. The image tag changes with every build. How does the Build stage communicate the new image URI to the Deploy stage?

**Q2.** CodeBuild runs your build commands inside a container. Building a Docker image requires running the Docker daemon. What environment flag unlocks elevated privileges to run the daemon inside a container?

**Q3.** Think about where traffic goes at each moment during a blue/green deploy. When does the green environment start receiving traffic? What happens if it fails health checks before the cutover completes?

**Q4.** A Manual Approval action is a gate. If the reviewer says "No", what happens to the current pipeline execution? Can it be retried, or must a new execution start?

**Q5.** Each stage in CodePipeline produces output artifacts (files) that the next stage consumes. Where are these files stored between stages?

**Q6.** CodeCommit is AWS's own Git service. GitHub is external. How does CodePipeline authenticate to GitHub without storing a personal access token as a secret?

**Q7.** CodeBuild runs `docker push`. ECR requires authentication. What two categories of IAM permissions does the CodeBuild role need: one for getting the Docker login token, and one for the actual image push operations?

**Q8.** ECS's native deployment controller (rolling) replaces tasks gradually. CodeDeploy ECS adds a different capability: running two versions simultaneously and shifting ALB traffic between them. What is the rollback mechanism for each?
