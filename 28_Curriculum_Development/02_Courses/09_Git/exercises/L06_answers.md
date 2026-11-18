# L06 Knowledge Check — Answers

1. **b** — Rebase creates new commits because each replayed commit has a different parent; different parent means different content means different SHA-1.
2. **b** — `fixup` silently drops the commit's message and merges its diff into the previous commit. `squash` opens the editor with both messages combined so you can edit the result.
3. **b** — `--force-with-lease` checks the remote ref; if someone else pushed since your last fetch, it refuses. Plain `--force` overwrites regardless.
4. **c** — `-x` appends `(cherry picked from commit <hash>)` to the message, creating a traceable audit trail.
5. **b** — When a commit replayed by rebase produces no diff (because the same change was already in the base), Git marks it as an empty commit. `--skip` advances past it.
6. The colleague's commits reference the old (now garbage-collectible) commits as parents. After the force-push, the remote branch history diverges from the colleague's local history; they will see their branch as "ahead" or in a conflicted state and cannot cleanly sync without manual intervention.
7. `git commit --fixup HEAD~1` then `git rebase -i --autosquash HEAD~3` (adjust the number so it covers the target commit and the fixup).
8. `git switch release/2.0 && git cherry-pick -x abc1234`
