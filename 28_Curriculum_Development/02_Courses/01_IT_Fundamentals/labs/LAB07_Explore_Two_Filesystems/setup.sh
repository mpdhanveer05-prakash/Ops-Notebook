#!/usr/bin/env bash
# C01-LAB07 setup (Ubuntu 24.04, run as your normal user inside c01-ubuntu; no sudo needed).
# Creates the scavenger-hunt tree in ~/c01-lab07 (or $C01_LAB07_DIR). Re-running rebuilds the tree
# but keeps an existing answers.txt.
set -euo pipefail
LAB="${C01_LAB07_DIR:-$HOME/c01-lab07}"

if [[ -e "$LAB" && ! -e "$LAB/.c01-lab07" ]]; then
  echo "FAIL $LAB exists but was not created by this lab; move it away first." >&2
  exit 1
fi
rm -rf "$LAB/shop" "$LAB/README-FIRST.txt"
mkdir -p "$LAB/shop/menu" "$LAB/shop/photos" "$LAB/shop/orders/.archive"
touch "$LAB/.c01-lab07"

cat > "$LAB/README-FIRST.txt" <<'TXT'
Brewbase shop files for C01-LAB07. Follow the lab README; write your answers in answers.txt.
TXT
printf 'item,size,price\nlatte,regular,3.20\nflat white,regular,3.00\ntea,regular,2.10\n' > "$LAB/shop/menu/drinks.csv"
# Deliberately misleading extension: this "PDF" is plain text.
printf 'Brewbase price list\nPrices include tax.\nLatte 3.20\nFlat white 3.00\n' > "$LAB/shop/menu/prices.pdf"
printf 'Secret house blend: 60%% Colombia, 40%% Ethiopia. Do not share.\n' > "$LAB/shop/.secret-recipe.txt"
printf 'order_id,item,qty\n1001,latte,2\n1002,tea,1\n' > "$LAB/shop/orders/.archive/orders-2026-10.csv"
printf 'order_id,item,qty\n1101,flat white,1\n' > "$LAB/shop/orders/orders-2026-11.csv"

# Two real images (16 x 16 pixels), stored here as base64 text so the script is self-contained.
base64 -d > "$LAB/shop/photos/latte.jpg" <<'B64'
/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAMCAgMCAgMDAwMEAwMEBQgFBQQEBQoHBwYIDAoMDAsK
CwsNDhIQDQ4RDgsLEBYQERMUFRUVDA8XGBYUGBIUFRT/2wBDAQMEBAUEBQkFBQkUDQsNFBQUFBQU
FBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBT/wAARCAAQABADASIA
AhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQA
AAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3
ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWm
p6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEA
AwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSEx
BhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElK
U1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3
uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDMtNP6
cVs2mn9OKuWmn9OK2rTT+nFfiVbEn61luL21P//Z
B64
base64 -d > "$LAB/shop/photos/logo.png" <<'B64'
iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8/9hAAAAAXNSR0IArs4c6QAAAARnQU1BAACx
jwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAI8SURBVDhPFcyxynYAAIDR/8Key1FKKaWUUkop
pZTlGwwGg8FgMBgMBoPBYHBDz997LuD8+wtwCHAMcApwDnAJcA1wC3AP8AjwDPAK8A7wCfAN8Avw
31+IQ4hjiFOIc4hLiGuIW4h7iEeIZ4hXiHeIT4hviF/4CyIcIhwjnCKcI1wiXCPcItwjPCI8I7wi
vCN8Inwj/KJfEOMQ4xjjFOMc4xLjGuMW4x7jEeMZ4xXjHeMT4xvjF/+CBIcExwSnBOcElwTXBLcE
9wSPBM8ErwTvBJ8E3wS/5BekOKQ4pjilOKe4pLimuKW4p3ikeKZ4pXin+KT4pvilvyDDIcMxwynD
OcMlwzXDLcM9wyPDM8MrwzvDJ8M3wy/7BTkOOY45TjnOOS45rjluOe45HjmeOV453jk+Ob45fvkv
KHAocCxwKnAucClwLXArcC/wKPAs8CrwLvAp8C3wK35BiUOJY4lTiXOJS4lriVuJe4lHiWeJV4l3
iU+Jb4lf+QsqHCocK5wqnCtcKlwr3CrcKzwqPCu8KrwrfCp8K/yqX1DjUONY41TjXONS41rjVuNe
41HjWeNV413jU+Nb41f/ggaHBscGpwbnBpcG1wa3BvcGjwbPBq8G7wafBt8Gv+YXtDi0OLY4tTi3
uLS4tri1uLd4tHi2eLV4t/i0+Lb4tb+gw6HDscOpw7nDpcO1w63DvcOjw7PDq8O7w6fDt8Ov+wU9
Dj2OPU49zj0uPa49bj3uPR49nj1ePd49Pj2+PX49/gfDfGmf6GgC4QAAAABJRU5ErkJggg==
B64

[[ -e "$LAB/answers.txt" ]] || cat > "$LAB/answers.txt" <<'TXT'
# C01-LAB07 answers. Replace each ? with your answer. Keep one key=value per line, no spaces around =.
home=?
photos_abs=?
archive_abs=?
rel_menu_to_latte=?
rel_shop_to_october=?
rel_archive_to_recipe=?
hidden_file=?
prices_real_type=?
root_fstype=?
root_avail_gb=?
TXT

echo "Lab ready in $LAB"
