# C09-L04 Knowledge check: answers

1. **B — Fast-forward merge, because main has no new commits since feature branched.** When main's tip is a direct ancestor of the branch being merged, Git only needs to advance the pointer. The count of commits on the feature branch is irrelevant.

2. **B — The most recent common ancestor commit of both branch tips.** Git traverses both histories backward until it finds the first shared commit. This is the starting baseline for a three-way merge.

3. **C — Git creates a merge commit with two parents.** `--no-ff` overrides the fast-forward optimisation. The merge commit records both the previous main tip and the feature tip as parents, preserving the branch structure in the graph.

4. **D — Both A and B work, but B is preferred.** `git stash save` is the legacy form; `git stash push -m` is the modern equivalent introduced in Git 2.13. Both produce an identical stash entry.

5. **D — Both B and C (they are identical).** `-d` and `--delete` are synonyms. Both refuse if the branch has unmerged commits. `-D` is the forced variant that skips the check.

6. **B — Three-way merge.** The graph shows that `main` advanced to `a1b2c3d` and `feature/retry` advanced to `d4e5f6a`, each from the shared ancestor `9f8e7d6`. Because the target branch has commits that are not reachable from the source, a three-way merge is required.

7. **B — It is removed from the list.** `git stash pop` applies the top stash entry and removes it from the stack. Use `git stash apply` to apply without removing.

8. **B — Those branches contain commits that cannot be reached from main.** `--no-merged` lists branches whose tip commits are unreachable from the given commit. It says nothing about where the branches were created from or whether they have conflicts.
