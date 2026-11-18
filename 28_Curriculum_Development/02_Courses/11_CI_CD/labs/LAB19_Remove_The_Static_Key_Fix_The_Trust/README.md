# C11-LAB19: Remove the static key, fix the trust

**Tier:** saas-free. **Cost:** Free (GitHub Actions free tier; AWS free tier or local OpenBao). **Time:** 90 to 120 minutes. **Automation:** manual (broken-start lab).

## Objective

Start from a GitHub Actions workflow that uses a long-lived `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` secret to push a Docker image to ECR. Remove the static credentials entirely and replace them with OIDC workload identity: GitHub Actions as the OIDC provider, an AWS IAM role that trusts GitHub's OIDC token, and `aws-actions/configure-aws-credentials` with `role-to-assume`. Success: no static AWS credentials exist anywhere in the repository or GitHub secrets; the pipeline still pushes to ECR; a forked repository's pipeline cannot assume the role.

## Environment and cost

- GitHub repository (public or private; GitHub Actions free tier).
- An AWS account (the IAM configuration is free; ECR free tier covers 500 MB per month).
- Alternative: a local OpenBao instance (from C11-L19) if you do not have an AWS account.

## Prerequisites

C11-L19 (the lesson), C11-LAB03 (GitHub Actions CI), and either an AWS account or a local OpenBao instance.

## The broken start

The repository you receive has:
- A workflow that uses `${{ secrets.AWS_ACCESS_KEY_ID }}` and `${{ secrets.AWS_SECRET_ACCESS_KEY }}`.
- An IAM user with `AmazonEC2ContainerRegistryPowerUser` attached.
- A GitHub secret `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` set in the repository.

Your task: reach the same outcome (push to ECR) with zero static credentials.

## Steps

1. **Create the OIDC identity provider in AWS IAM** (IAM > Identity providers > Add provider). Provider URL: `https://token.actions.githubusercontent.com`. Audience: `sts.amazonaws.com`.
2. **Create an IAM role** with a trust policy that restricts to your repository and branch:
   ```json
   {
     "Effect": "Allow",
     "Principal": { "Federated": "arn:aws:iam::<account>:oidc-provider/token.actions.githubusercontent.com" },
     "Action": "sts:AssumeRoleWithWebIdentity",
     "Condition": {
       "StringLike": {
         "token.actions.githubusercontent.com:sub": "repo:<owner>/<repo>:ref:refs/heads/main"
       },
       "StringEquals": {
         "token.actions.githubusercontent.com:aud": "sts.amazonaws.com"
       }
     }
   }
   ```
3. **Attach `AmazonEC2ContainerRegistryPowerUser`** to the new role.
4. **Update the workflow** to use `aws-actions/configure-aws-credentials` with `role-to-assume: <role-arn>` and `aws-region`. Remove `aws-access-key-id` and `aws-secret-access-key` inputs.
5. **Add `permissions: id-token: write` and `contents: read`** at the job level.
6. **Delete the static secrets** from GitHub (Settings > Secrets and variables > Actions).
7. **Delete the IAM user** you replaced.
8. **Push to main** and confirm the workflow assumes the role and pushes to ECR with no static key.
9. **Verify the trust policy restriction**: fork the repository and push to the fork's main branch. The `AssumeRoleWithWebIdentity` call must be denied (the sub claim does not match the condition).

## Common mistakes

- Forgetting `permissions: id-token: write` — GitHub does not issue an OIDC token without it.
- Using `StringEquals` instead of `StringLike` for the `sub` claim when allowing multiple branches — only exact-match branches can assume the role.
- Leaving the IAM user in place — the old key can still be used even if the GitHub secret is deleted.

## Success criteria

- No `AWS_ACCESS_KEY_ID` or `AWS_SECRET_ACCESS_KEY` secret exists in the GitHub repository.
- No IAM user exists for the pipeline.
- The workflow pushes to ECR by assuming the role with a short-lived token.
- A forked repository's pipeline cannot assume the role (denied by the trust policy condition).
