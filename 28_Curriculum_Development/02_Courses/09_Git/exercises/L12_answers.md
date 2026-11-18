# L12 Knowledge Check — Answers

1. **b** — Feature flags allow code to be merged to trunk while remaining invisible to users, eliminating the need for long-lived feature branches.
2. **c** — GitLab flow adds environment branches (staging, pre-production, production) or release branches that sit downstream of main.
3. **a** — In Gitflow, hotfixes are created from `main` because main contains the released code. The fix is later merged back to develop so it is not lost.
4. **b** — A merge queue serialises and tests each PR in the context of the current main before actually merging. This prevents "passes in isolation, breaks in combination" failures.
5. **c** — Deploying 15 times per day is continuous delivery; trunk-based development or GitHub flow with very short-lived branches is the standard choice.
6. A merge queue solves this: each PR is tested against the current state of main (after all previously queued PRs) before merging. Without a queue, required status checks test the branch against the base branch at the time the PR was opened, not the current tip of main.
7. `git switch -c release/1.2 develop` → (version bump commit) → `git switch main && git merge --no-ff release/1.2` → `git tag -a v1.2.0 -m "Release v1.2.0"` → `git switch develop && git merge --no-ff release/1.2` → `git branch -d release/1.2`.
8. No — different products need different strategies. The mobile app should use Gitflow or release branches (versioned, infrequently shipped). The web dashboard should use trunk-based or GitHub flow (frequently deployed, no multiple versions). Using Gitflow for both adds unnecessary ceremony to the web dashboard; using trunk-based for both makes the mobile release process unmanageable.
