# C10-L06 Continuous integration, delivery and deployment: reference solution

Status: `setup.sh`, `check.sh` (fails after setup), `solution.sh` and `check.sh` (passes) and `cleanup.sh` were run in Git Bash on Windows with Git 2.56.0 and Python 3.13.17 on 2026-11-13. Not run on Ubuntu 24.04 or in CI. The GitHub steps (Actions run, branch protection) and the `ci.yml` workflow were **not** run on GitHub.

## What happened

- Start: one commit with a menu service whose prices are floats in dollars.
- PR 1 (`price-in-cents`): prices become whole cents and `price_label` formats cents. Green on its own.
- PR 2 (`add-oat-latte`): adds `MENU["oat latte"] = 4.6` (dollars) and a test. Green on its own, because it was based on the old code.
- The two merges are textually compatible. After the second merge, `price_label(4.6)` evaluates `4.6 % 100` as a float and the format code `d` raises `ValueError`. Three tests error, because `menu_labels()` fails for every caller.
- `git bisect run ./run_ci.sh` reports the merge of PR 2 (tag `broken-main`) as the first bad commit. No single pull request was wrong; the combination was.

## Reference fix

Branch `fix-oat-latte-price`: put the oat latte in `MENU` as `460`, and add

```python
def test_prices_are_integer_cents(self):
    for name, price in MENU.items():
        with self.subTest(item=name):
            self.assertIsInstance(price, int)
```

Merge with `--no-ff`. A revert of the PR 2 merge (`git revert -m 1 <merge id>`) is equally acceptable as the first response; then the oat latte returns in a new pull request in cents.

## Protection settings (PROTECTION.md)

Require a pull request; require the status check `test`; require branches to be up to date before merging (or use a merge queue); no bypass for administrators. The up-to-date requirement is what would have forced PR 2 to be re-tested on top of PR 1 before merging, and the required check stops anything merging while main is red.

## Marking notes

- 4 marks: `check.sh` passes in full.
- 3 marks: the explanation of the failure is a combination or semantic conflict, not blame; both PRs shown green alone.
- 3 marks: choice of revert or forward fix is justified (cause clear and small, or restoring a known state first).
- 3 marks: the regression test actually fails on a float price (try it: put `4.6` in `MENU` and run the tests).
- 2 marks: protection settings tied to this failure.
- Optional GitHub part: 2 bonus marks for a screenshot or log excerpt showing the red run and a blocked merge. Do not include tokens.
- Pass: 12 of 15. Common wrong answers: blaming the author of PR 2; fixing by deleting the failing test; changing the format code to accept floats and so hiding the unit mismatch; leaving main red while discussing.
