# L09 Knowledge Check — Answers

1. **b** — Squash and merge combines all feature-branch commits into a single commit on main. The feature branch itself is not deleted by this action (the platform offers to delete it separately).
2. **c** — Draft PRs/MRs are explicitly for work-in-progress; they can receive comments and CI runs but cannot be merged while in draft state.
3. **b** — Closing keywords take effect when the PR is merged into the **default** branch of the repository. Merging into a non-default branch does not close the issue.
4. **c** — "Request changes" creates a blocking review. The PR cannot be merged (if branch protection is configured to require reviews) until the reviewer dismisses their review or submits an approving review.
5. **a** — GitLab calls the squash option "Squash commits". "Fast-forward merge" is GitLab's rebase-then-fast-forward option.
6. `gh pr create --title "feat: increase timeout" --base main --head feature/timeout`
7. **Merge from main**: fast to do, no force-push needed, but adds a merge commit to the feature branch making the diff noisier. Good for long-running branches with multiple collaborators. **Rebase**: produces a clean linear history and clean diff, but requires a force-push and is disruptive if others have fetched the branch. Good for personal short-lived branches.
8. `gh pr merge 7 --squash --delete-branch`
