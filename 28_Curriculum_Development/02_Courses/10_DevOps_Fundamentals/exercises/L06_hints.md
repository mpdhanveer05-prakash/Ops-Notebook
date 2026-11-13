# C10-L06 Continuous integration, delivery and deployment: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: reading the failure</summary>

Run `./run_ci.sh` and scroll to the first traceback. The last line is the error (`ValueError: Unknown format code 'd' for object of type 'float'`); the lines above it show which function raised it. Ask which value is a float, and where it was defined.
</details>

<details>
<summary>Hint 2: understanding the history</summary>

`git log --graph --oneline --all` shows two branches that start from the same commit. Check out each branch tip and run `./run_ci.sh`, then `git checkout main`. If both are green, the failure exists only in their combination.
</details>

<details>
<summary>Hint 3: git bisect</summary>

`git bisect start HEAD <good-commit>` then `git bisect run ./run_ci.sh`. The first commit of the repository is a good starting point: `git rev-list --max-parents=0 HEAD`. Finish with `git bisect reset` so you are back on main. Bisect reports the first commit where the command starts to fail; here that is a merge.
</details>

<details>
<summary>Hint 4: the fix</summary>

Every value in `MENU` must be an integer number of cents. The oat latte costs 4.60 dollars, which is 460 cents. Create a branch, change the value, and add a test that loops over `MENU.items()` and uses `self.assertIsInstance(price, int)`. Run the tests before you commit; merge with `git merge --no-ff` so the fix arrives as a merge from a branch.
</details>

<details>
<summary>Hint 5: ANALYSIS.md and PROTECTION.md</summary>

`git rev-parse broken-main | cut -c1-7` prints the id check.sh looks for. In PROTECTION.md, name the required check as `test` and say that branches must be up to date before merging (or that a merge queue is used). In ANALYSIS.md explain the failure as a combination, not as one author's mistake. Commit both files on main; the working tree must be clean.
</details>

<details>
<summary>Hint 6: check.sh still fails</summary>

Read the FAIL lines. The usual causes: you are on a branch, uncommitted files, the tag `broken-main` was deleted or moved, the regression test does not use `isinstance` or `assertIsInstance` with `int`, or the workflow file was edited to drop the `pull_request` trigger.
</details>
