#!/usr/bin/env bash
# C10-LAB06 setup: builds a small git repository whose main branch is red after two merged pull requests.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c10-lab06}"
REPO="$LAB_DIR/brewbase-menu"
rm -rf "$REPO"
mkdir -p "$REPO/menu_service" "$REPO/tests" "$REPO/.github/workflows"
cd "$REPO"
git init -q -b main
git config user.name "Lab Learner"
git config user.email "learner@example.invalid"
git config commit.gpgsign false
git config core.autocrlf false

D="2026-10-26T10:00:00"   # fixed dates so the history is the same for everyone
commit() { # message, date
  git add -A
  GIT_AUTHOR_DATE="$2" GIT_COMMITTER_DATE="$2" git commit -q -m "$1"
}
merge() { # branch, message, date
  GIT_AUTHOR_DATE="$3" GIT_COMMITTER_DATE="$3" git merge -q --no-ff "$1" -m "$2"
}

cp "$HERE/files/ci.yml" .github/workflows/ci.yml
cp "$HERE/files/run_ci.sh" run_ci.sh
chmod +x run_ci.sh
touch menu_service/__init__.py
cat > menu_service/menu.py <<'PY'
"""Brewbase menu service (tiny sample). Prices are in dollars."""

MENU = {
    "espresso": 2.5,
    "flat white": 3.2,
    "cold brew": 3.8,
}

# New and seasonal items are added below.


def price_label(price):
    """Return the label shown on the menu board for a price in dollars."""
    return f"{price:.2f}"


def menu_labels():
    """Return {item name: label} for every item on the menu."""
    return {name: price_label(price) for name, price in MENU.items()}
PY
cat > tests/test_menu.py <<'PY'
import unittest

from menu_service.menu import menu_labels, price_label


class MenuTests(unittest.TestCase):
    def test_flat_white_label(self):
        self.assertEqual(menu_labels()["flat white"], "3.20")

    def test_every_item_has_a_label(self):
        self.assertGreaterEqual(set(menu_labels()), {"espresso", "flat white", "cold brew"})

    def test_price_label_pads_to_two_decimals(self):
        self.assertEqual(price_label(2.5), "2.50")


if __name__ == "__main__":
    unittest.main()
PY
printf '# brewbase-menu\n\nTiny sample service for the C10-LAB06 lab. Run the tests with ./run_ci.sh\n' > README.md
printf '__pycache__/\n*.pyc\n' > .gitignore
commit "Add menu service with unit tests and CI workflow" "$D"

git checkout -q -b price-in-cents
cat > menu_service/menu.py <<'PY'
"""Brewbase menu service (tiny sample). Prices are in whole cents."""

MENU = {
    "espresso": 250,
    "flat white": 320,
    "cold brew": 380,
}

# New and seasonal items are added below.


def price_label(cents):
    """Return the label shown on the menu board for a price in whole cents."""
    return f"{cents // 100}.{cents % 100:02d}"


def menu_labels():
    """Return {item name: label} for every item on the menu."""
    return {name: price_label(cents) for name, cents in MENU.items()}
PY
cat > tests/test_menu.py <<'PY'
import unittest

from menu_service.menu import menu_labels, price_label


class MenuTests(unittest.TestCase):
    def test_flat_white_label(self):
        self.assertEqual(menu_labels()["flat white"], "3.20")

    def test_every_item_has_a_label(self):
        self.assertGreaterEqual(set(menu_labels()), {"espresso", "flat white", "cold brew"})

    def test_price_label_pads_to_two_decimals(self):
        self.assertEqual(price_label(250), "2.50")

    def test_price_label_small_amount(self):
        self.assertEqual(price_label(5), "0.05")


if __name__ == "__main__":
    unittest.main()
PY
commit "Store prices as integer cents to avoid float rounding (PR 1)" "2026-10-26T11:00:00"

git checkout -q main
git checkout -q -b add-oat-latte
cat > menu_service/menu.py <<'PY'
"""Brewbase menu service (tiny sample). Prices are in dollars."""

MENU = {
    "espresso": 2.5,
    "flat white": 3.2,
    "cold brew": 3.8,
}

# New and seasonal items are added below.
MENU["oat latte"] = 4.6


def price_label(price):
    """Return the label shown on the menu board for a price in dollars."""
    return f"{price:.2f}"


def menu_labels():
    """Return {item name: label} for every item on the menu."""
    return {name: price_label(price) for name, price in MENU.items()}
PY
cat > tests/test_oat_latte.py <<'PY'
import unittest

from menu_service.menu import menu_labels


class OatLatteTests(unittest.TestCase):
    def test_oat_latte_label(self):
        self.assertEqual(menu_labels()["oat latte"], "4.60")


if __name__ == "__main__":
    unittest.main()
PY
commit "Add oat latte to the menu (PR 2)" "2026-10-26T11:30:00"

git checkout -q main
merge price-in-cents "Merge pull request #1 from price-in-cents: store prices as integer cents" "2026-10-26T12:00:00"
merge add-oat-latte "Merge pull request #2 from add-oat-latte: add oat latte to the menu" "2026-10-26T12:20:00"
git tag broken-main
cd "$REPO"
echo "Repository ready: $REPO (branch main, tag broken-main)"
echo "Run ./run_ci.sh inside it to see main fail."
