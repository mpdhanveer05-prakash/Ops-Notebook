#!/usr/bin/env bash
# C01-LAB07 reference solution (Ubuntu 24.04): the commands a learner would type, as a script.
set -euo pipefail
LAB="${C01_LAB07_DIR:-$HOME/c01-lab07}"

cd "$LAB/shop/photos"
pwd                                   # absolute path of the photos directory
if [[ -e latte.jpg ]]; then
  mv latte.jpg latte.txt              # change the name only; the bytes stay the same
fi
file latte.txt                        # still: JPEG image data, ...

cd ..                                 # now in shop/
ls -a                                 # -a shows hidden entries such as .secret-recipe.txt
file menu/prices.pdf                  # the extension says PDF; the content is text
ls -a orders                          # .archive is a hidden directory

fstype=$(df --output=fstype / | tail -n 1 | tr -d ' ')
avail=$(df -BG --output=avail / | tail -n 1 | tr -dc '0-9')

cat > "$LAB/answers.txt" <<EOF
# C01-LAB07 answers (reference solution)
home=$HOME
photos_abs=$LAB/shop/photos
archive_abs=$LAB/shop/orders/.archive
rel_menu_to_latte=../photos/latte.txt
rel_shop_to_october=orders/.archive/orders-2026-10.csv
rel_archive_to_recipe=../../.secret-recipe.txt
hidden_file=.secret-recipe.txt
prices_real_type=text
root_fstype=$fstype
root_avail_gb=$avail
EOF
echo "answers written to $LAB/answers.txt"
