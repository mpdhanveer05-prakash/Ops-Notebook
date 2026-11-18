# L08 Knowledge Check — Answers

1. **c** — GitLab uses the term "merge request" (MR) instead of "pull request" (PR). The concept is identical.
2. **c** — Bitbucket Server reached end of support on 15 February 2024 (DEP-75).
3. **b** — AWS CodeCommit closed to new customers in 2024 (DEP-15). It is not renamed; CodeCatalyst is a separate product.
4. **c** — GitHub calls the team container an "organisation". GitLab uses "group"; Bitbucket Cloud uses "workspace".
5. **b** — The welcome message means the SSH handshake succeeded and GitHub/GitLab recognised your key. It does not grant or confirm specific repository permissions.
6. `git remote add gitlab git@gitlab.com:asha/brewbase-ops.git`
7. Bitbucket Server reached end of support in February 2024. New deployments should use Bitbucket Data Center (the remaining self-managed Atlassian product) or a different platform. Existing installations should be migrating.
8. `gh repo create brewbase-ops --private --source . --remote github --push`
