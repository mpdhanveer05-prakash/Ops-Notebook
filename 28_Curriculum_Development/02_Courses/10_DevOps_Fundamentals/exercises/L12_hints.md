# C10-L12 An end-to-end DevOps workflow walkthrough: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: pick a fault that tests miss but a smoke check catches</summary>

The existing tests check that ids are unique and every item has an id and a name, and that the build produces a page containing every item name. A duplicated id fails the first test (so it would be caught in the pull request: choose a different one). Faults that pass the tests and fail the smoke check: a price key that is missing or misspelled in a new item (the build tolerates a missing key and prints $NaN). Note that a price of `null` or `"3,80"` makes `float()` raise an error, so the build and therefore the pull request checks would fail: a different, earlier kind of detection.
</details>

<details>
<summary>Hint 2: where to find timestamps on GitHub</summary>

First commit time: the commits list of your branch (hover over the age to see the exact time) or `git log --format=%aI`. Deployment time: open the Actions run for the tag and read the start and finish times of the `deploy` job; the Environments page also lists each deployment. Smoke result: the `smoke-live` job's finish time.
</details>

<details>
<summary>Hint 3: converting time zones</summary>

GitHub shows local times in the UI; Git's `%aI` shows an offset. Convert everything to one zone (UTC is easiest) before subtracting, and write the zone in your evidence pack.
</details>

<details>
<summary>Hint 4: reverting a merged pull request</summary>

On a merge commit use `git revert -m 1 <merge-commit>`. If you used squash merge, the commit on `main` is an ordinary commit with one parent, so use `git revert <commit>` without `-m`. If `main` is protected, push the revert on a branch and open a pull request.
</details>

<details>
<summary>Hint 5: a good improvement</summary>

Tie it to something you measured: "the fault passed the unit tests and was found 8 minutes after release; a test that every item has a numeric price would have failed the pull request and removed the recovery time altogether". Prefer one specific change over a list.
</details>
