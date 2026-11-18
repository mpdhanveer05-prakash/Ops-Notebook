# L06 Practical Assignment — Hints

**Hint 1 (Rebase with conflict):**
Run `git rebase main` from the feature branch. When a conflict appears, edit the file, `git add` it and `git rebase --continue`.

**Hint 2 (Interactive rebase):**
Run `git rebase -i main`. In the editor, change `pick` to `fixup` for the typo commit, change `pick` to `drop` for each WIP commit, and move lines to reorder. Save and close.

**Hint 3 (Conventional Commits messages):**
Use `reword` in the interactive rebase to rename commits. The format is `type(scope): short description` — e.g. `feat(orders-api): add retry logic`.

**Hint 4 (Cherry-pick):**
`git log main --oneline` to find the rollback commit hash. `git switch release/2.1` then `git cherry-pick -x <hash>`.
