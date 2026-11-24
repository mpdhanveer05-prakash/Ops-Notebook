---
lesson: C18-L23
type: answers
---

# L23 Answers — Azure DevOps and delivering to Azure

**Q1.** What is a workload identity federation service connection in Azure DevOps?

A workload identity federation service connection allows an Azure DevOps pipeline to authenticate to Azure using OIDC tokens instead of a client secret or certificate. Azure DevOps acts as an OIDC provider and issues a token for each pipeline run. An Entra ID App Registration (or managed identity) trusts that token via a federated credential. Because no client secret is stored in Azure DevOps, there is no secret to rotate or leak.

**Q2.** What is a Deployment Environment in Azure DevOps and what two protections does it provide?

A Deployment Environment represents a target (such as production or staging) in Azure DevOps. It provides: (1) **approval gates** — a human approver must approve the pipeline run before it deploys to that environment; (2) **deployment history** — a record of every deployment to the environment, who triggered it, and what commit was deployed. Brewbase uses a production environment with two required approvers for all production deployments.

**Q3.** How does GitHub Actions OIDC authentication to Azure compare to Azure DevOps workload identity federation?

Both use OIDC federated credentials on an Azure managed identity or App Registration, eliminating stored secrets. GitHub Actions uses `azure/login@v2` with `client-id`, `tenant-id`, and `subscription-id` parameters; the workflow must have `permissions: id-token: write`. Azure DevOps uses a service connection backed by a federated credential and the pipeline uses `AzureCLI@2` or `AzureRm@*` tasks. The underlying Azure trust mechanism is identical.

**Q4.** A Brewbase pipeline deploys to App Service using `az webapp deploy`. After the pipeline completes, the app still serves the old version. What should be checked?

Check whether the pipeline is deploying to the production slot or to the staging slot. If the pipeline deploys to staging and no slot swap step follows, the production slot continues to run the old version. Also verify that the deployment completed successfully and was not silently skipped by a failed health check or a missed `--restart` flag.
