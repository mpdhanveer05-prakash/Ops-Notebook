# L05 Knowledge Check — Answers

1. **b** — The `||||||| merged common ancestors` to `=======` section shows the common ancestor version, what both sides changed *from*.
2. **c** — `git merge --abort` is the safe way to cancel a merge in progress. `git reset --hard HEAD` also works but is less explicit and can surprise you if you have staged work.
3. **c** — `--theirs` is the incoming branch (the one being merged in), not HEAD.
4. **b** — `rerere.enabled true` enables Reuse Recorded Resolution; the other options configure style, tool and line endings.
5. **b** — A modify/delete conflict means exactly one branch modified the file and the other deleted it.
6. **b** — Git checks all conflicts before continuing; it will not commit while any file is still marked conflicted.
7. `git config --global merge.tool vscode` and `git config --global mergetool.vscode.cmd 'code --wait $MERGED'`. The `--wait` flag is required so Git waits until you close the VS Code tab.
8. The engineer staged and committed the file without removing the conflict markers. `git grep '<<<<<<<'` shows them. Fix: `git revert <bad-commit>` then redo the merge correctly, or `git reset HEAD~1 --mixed` if the commit is local and not shared, edit the file, and re-commit.
