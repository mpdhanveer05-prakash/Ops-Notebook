#!/usr/bin/env bash
# C01-LAB07 check (Ubuntu 24.04). Prints PASS/FAIL lines; exits non-zero if anything fails.
#   ./check.sh            check the renamed image and the 10 answers in ~/c01-lab07/answers.txt
#   ./check.sh --cleaned  check that cleanup.sh removed the lab folder
set -euo pipefail
LAB="${C01_LAB07_DIR:-$HOME/c01-lab07}"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$(( fails + 1 )); }

if [[ "${1:-}" == "--cleaned" ]]; then
  if [[ -e "$LAB" ]]; then fail "$LAB still exists"; else pass "$LAB removed"; fi
  (( fails == 0 )) || exit 1
  exit 0
fi

if [[ ! -d "$LAB/shop" ]]; then
  echo "FAIL $LAB/shop not found: run setup.sh first"
  exit 1
fi

# --- the tree: latte.jpg renamed to latte.txt and still a JPEG -------------------------------
photos="$LAB/shop/photos"
if [[ -e "$photos/latte.jpg" ]]; then fail "photos/latte.jpg still exists (rename it to latte.txt)"; else pass "photos/latte.jpg no longer exists"; fi
if [[ -f "$photos/latte.txt" ]]; then
  pass "photos/latte.txt exists"
  if file -b "$photos/latte.txt" | grep -q '^JPEG image data'; then pass "latte.txt is still a JPEG image"; else fail "latte.txt is not a JPEG any more: $(file -b "$photos/latte.txt")"; fi
else
  fail "photos/latte.txt not found"
fi

# --- answers ----------------------------------------------------------------------------------
answers="$LAB/answers.txt"
get() { # value for key $1, without surrounding spaces or a trailing slash (except for "/")
  local v
  v=$(tr -d '\r' < "$answers" | sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" | head -n 1 | sed 's/[[:space:]]*$//')
  [[ "$v" == "/" ]] || v="${v%/}"
  printf '%s' "$v"
}
# resolves a relative path $2 starting from directory $1 (the target need not exist)
resolve() { (cd "$1" && realpath -m -- "$2"); }

if [[ ! -f "$answers" ]]; then
  fail "answers.txt not found in $LAB"
else
  home_real=$(realpath -m -- "$HOME")
  check_abs() { # key, expected absolute path, description
    local v; v=$(get "$1")
    if [[ "$v" != /* ]]; then fail "$1: '$v' is not an absolute path (it must start with /)"
    elif [[ "$(realpath -m -- "$v")" == "$(realpath -m -- "$2")" ]]; then pass "$1: $3"
    else fail "$1: '$v' is not $3"; fi
  }
  check_rel() { # key, start directory, expected target, description
    local v; v=$(get "$1")
    if [[ -z "$v" || "$v" == "?" ]]; then fail "$1: no answer"
    elif [[ "$v" == /* || "$v" == "~"* ]]; then fail "$1: '$v' is absolute; a relative path must not start with / or ~"
    elif [[ "$(resolve "$2" "$v")" == "$(realpath -m -- "$3")" ]]; then pass "$1: $4"
    else fail "$1: '$v' from $(basename "$2")/ does not lead to $4"; fi
  }

  check_abs home "$home_real" "your home directory"
  check_abs photos_abs "$LAB/shop/photos" "the photos directory"
  check_abs archive_abs "$LAB/shop/orders/.archive" "the hidden archive directory"
  check_rel rel_menu_to_latte "$LAB/shop/menu" "$LAB/shop/photos/latte.txt" "photos/latte.txt"
  check_rel rel_shop_to_october "$LAB/shop" "$LAB/shop/orders/.archive/orders-2026-10.csv" "the October orders file"
  check_rel rel_archive_to_recipe "$LAB/shop/orders/.archive" "$LAB/shop/.secret-recipe.txt" "the hidden recipe file"

  v=$(get hidden_file)
  if [[ "$v" == ".secret-recipe.txt" ]]; then pass "hidden_file: .secret-recipe.txt"; else fail "hidden_file: '$v' is not the hidden file in shop/"; fi

  v=$(get prices_real_type | tr '[:upper:]' '[:lower:]')
  if [[ "$v" == *text* || "$v" == *ascii* ]]; then pass "prices_real_type: prices.pdf is really text"; else fail "prices_real_type: '$v' (run: file shop/menu/prices.pdf)"; fi

  want_fs=$(df --output=fstype / | tail -n 1 | tr -d ' ')
  v=$(get root_fstype | tr '[:upper:]' '[:lower:]')
  if [[ "$v" == "$want_fs" ]]; then pass "root_fstype: $want_fs"; else fail "root_fstype: '$v' does not match the type of / reported by df"; fi

  want_gb=$(df -BG --output=avail / | tail -n 1 | tr -dc '0-9')
  v=$(get root_avail_gb | tr -dc '0-9')
  if [[ -n "$v" ]] && (( v >= want_gb - 2 && v <= want_gb + 2 )); then pass "root_avail_gb: ${v} GB (df now says ${want_gb}G)"
  else fail "root_avail_gb: '${v}' is not within 2 GB of the free space on / (df -BG /)"; fi
fi

if (( fails > 0 )); then
  echo "RESULT: $fails check(s) failed"
  exit 1
fi
echo "RESULT: all checks passed"
