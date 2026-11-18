# L05 Practical Assignment — Hints

**Hint 1 (Problem 1 — committed markers):**
Run `git log --oneline -5` to find the bad merge commit. Use `git revert -m 1 <hash>` to create a revert commit. Then re-run the merge from a clean state.

**Hint 2 (Problem 2 — wrong side chosen):**
Create a new commit that replaces `scripts/health.sh` with the content from the incoming branch. Use `git show feature/timeout:scripts/health.sh > scripts/health.sh` to get the right content, then commit.

**Hint 3 (Problem 3 — legacy.conf kept when it should be deleted):**
Run `git rm config/legacy.conf` and commit with a message explaining the resolution. The incoming branch intended to remove it.

**Hint 4 (General):**
After each fix, run `git grep '<<<<<<<'` to confirm no markers remain, and run the provided test script.
