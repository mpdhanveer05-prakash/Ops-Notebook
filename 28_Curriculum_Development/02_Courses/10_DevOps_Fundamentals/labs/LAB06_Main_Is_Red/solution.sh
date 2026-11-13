#!/usr/bin/env bash
# C10-LAB06 reference solution: find the breaking change with git bisect, fix forward through a pull-request style merge,
# add a regression test, and write down the branch protection settings.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c10-lab06}"
REPO="$LAB_DIR/brewbase-menu"
cd "$REPO"
git checkout -q main

echo "== 1. Find the first bad commit automatically =="
GOOD="$(git rev-list --max-parents=0 HEAD)"
git bisect start HEAD "$GOOD" >/dev/null
git bisect run ./run_ci.sh >/dev/null 2>&1 || true
git bisect log | grep -E "^# first 'bad' commit" || true
git bisect reset >/dev/null 2>&1

echo "== 2. Fix forward on a branch =="
git checkout -q -b fix-oat-latte-price
cat > menu_service/menu.py <<'PY'
"""Brewbase menu service (tiny sample). Prices are in whole cents."""

MENU = {
    "espresso": 250,
    "flat white": 320,
    "cold brew": 380,
    "oat latte": 460,
}


def price_label(cents):
    """Return the label shown on the menu board for a price in whole cents."""
    return f"{cents // 100}.{cents % 100:02d}"


def menu_labels():
    """Return {item name: label} for every item on the menu."""
    return {name: price_label(cents) for name, cents in MENU.items()}
PY
cat > tests/test_menu.py <<'PY'
import unittest

from menu_service.menu import MENU, menu_labels, price_label


class MenuTests(unittest.TestCase):
    def test_flat_white_label(self):
        self.assertEqual(menu_labels()["flat white"], "3.20")

    def test_every_item_has_a_label(self):
        self.assertGreaterEqual(set(menu_labels()), {"espresso", "flat white", "cold brew", "oat latte"})

    def test_price_label_pads_to_two_decimals(self):
        self.assertEqual(price_label(250), "2.50")

    def test_price_label_small_amount(self):
        self.assertEqual(price_label(5), "0.05")

    def test_prices_are_integer_cents(self):
        # Regression test for the red main: a price written in dollars (4.6) slipped in next to prices in cents.
        for name, price in MENU.items():
            with self.subTest(item=name):
                self.assertIsInstance(price, int)


if __name__ == "__main__":
    unittest.main()
PY
./run_ci.sh >/dev/null 2>&1 && echo "tests green on the fix branch"
git add -A
git commit -q -m "Fix main: oat latte price in cents, add regression test for integer prices"
git checkout -q main
git merge -q --no-ff fix-oat-latte-price -m "Merge pull request #3 from fix-oat-latte-price: fix red main and guard price units"

echo "== 3. Write the protection settings =="
cat > PROTECTION.md <<'MD'
# Branch protection settings for main (GitHub: Settings > Rules or Branches)

- Require a pull request before merging main.
- Require status checks to pass before merging: select the check named `test` (job `test` of the `ci` workflow).
- Require branches to be up to date before merging, so a pull request is tested against the current main (or use a merge queue, which tests the merge result).
- Do not allow bypassing the above settings for administrators.

Why: PR 1 (price units) and PR 2 (oat latte) were each green alone. Each was tested against an older main, so nobody ran the tests on the combination until after the second merge. Requiring up-to-date branches or a merge queue makes the combination run before it reaches main.

Stop-the-line rule: when main is red, the next change to main is the fix or a revert. Nothing else merges.
MD
git add -A
git commit -q -m "Document required branch protection settings"
echo "== 4. Write ANALYSIS.md =="
BAD="$(git rev-parse broken-main | cut -c1-7)"
cat > ANALYSIS.md <<MD
# Analysis of the red main

First bad commit found by git bisect: $BAD (the merge of pull request #2).

PR 1 changed prices from dollars to whole cents and PR 2 added an oat latte priced in dollars (4.6). Each was green on its own branch, because PR 1 never saw the new item and PR 2 was tested against the old price format. Git merged them without a textual conflict, but the combination is a semantic conflict: a float price reaches code that formats whole cents, so the menu raises a ValueError. No single pull request was wrong.

I fixed forward on a branch (the cause was clear and small): the oat latte is now 460 cents, with a regression test that every price is an int. A revert of the second merge would also have been acceptable.

Protection: require status checks (the test job) so nothing merges while red, and require branches to be up to date (or use a merge queue) so each pull request is tested on top of the current main.
MD
git add -A
git commit -q -m "Add analysis of the red main"
./run_ci.sh >/dev/null 2>&1 && echo "main is green"
