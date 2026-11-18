#!/usr/bin/env bash
# C09-LAB11 setup: builds a shared bare repository and a clone of brewbase-ops, then produces a bad day:
#   1. a hard reset that "lost" two days of unpushed commits on main
#   2. a deleted, never-pushed feature branch (feature/loyalty-points)
#   3. a price regression somewhere in the last 40 commits (detected by tools/test-price.sh)
#   4. a fake API token committed and pushed to the shared repository (then "removed" in a later commit)
#   plus leftover untracked debugging files in the working tree.
# Work directory: ~/c09-lab11 (override with C09_LAB11_DIR). Re-running setup rebuilds everything from scratch.
# Commit dates and identities are fixed, so every learner gets the same commit IDs for the setup history.
set -euo pipefail
LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="${C09_LAB11_DIR:-$HOME/c09-lab11}"
TOKEN="bbtok_FAKE_4f9a2c7e81d05b36"   # fake, but treat it as real: that is the exercise

if [[ -e "$WORK" && ! -e "$WORK/.c09-lab11" ]]; then
  echo "FAIL $WORK exists but was not created by this lab; move it away first." >&2
  exit 1
fi
rm -rf -- "$WORK"
mkdir -p "$WORK/tools"
touch "$WORK/.c09-lab11"
cp "$LAB_DIR/files/test-price.sh" "$WORK/tools/test-price.sh"
chmod +x "$WORK/tools/test-price.sh"

export GIT_AUTHOR_NAME="Brewbase Ops" GIT_AUTHOR_EMAIL="ops@brewbase.example"
export GIT_COMMITTER_NAME="Brewbase Ops" GIT_COMMITTER_EMAIL="ops@brewbase.example"
export GIT_CONFIG_NOSYSTEM=1          # ignore system-wide settings such as core.autocrlf on Windows
when=1792985400                       # 2026-10-26 09:00 +0530; each commit is 5 hours after the previous one
at() { export GIT_AUTHOR_DATE="$1 +0530" GIT_COMMITTER_DATE="$1 +0530"; }
g() { git -c commit.gpgsign=false -c tag.gpgsign=false -c core.autocrlf=false -c core.hooksPath=/dev/null "$@"; }

git init -q --bare -b main "$WORK/shared.git"
git init -q -b main "$WORK/brewbase-ops"
cd "$WORK/brewbase-ops"
g config core.autocrlf false
g remote add origin ../shared.git

put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" > "$1"; }
add() { mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" >> "$1"; }
commit() { at "$when"; when=$((when + 18000)); g add -A; g commit -q -m "$1"; }

# ---------------------------------------------------------------- history (50 commits on main)
put .gitattributes '* text=auto eol=lf'
put README.md '# brewbase-ops

Operations toolkit for the Brewbase coffee-ordering service.'
commit "chore: start brewbase-ops repository"                                         # 1
put config/menu.csv 'item,price_inr
latte,180
cappuccino,165
espresso,120'
commit "feat(menu): add menu prices"                                                  # 2
put bin/price.sh '#!/usr/bin/env bash
# price.sh ITEM QTY - order total in rupees including 5% GST
set -euo pipefail
menu="$(dirname "$0")/../config/menu.csv"
item=${1:?item} qty=${2:?quantity}
unit=$(awk -F, -v i="$item" '"'"'$1 == i {print $2}'"'"' "$menu")
if [[ -z $unit ]]; then echo "unknown item: $item" >&2; exit 2; fi
subtotal=$((unit * qty))
# GST is 5%; round half up to whole rupees
tax=$(( (subtotal * 5 + 50) / 100 ))
echo $((subtotal + tax))'
commit "feat(price): add price calculator with GST"                                   # 3
add README.md '
Price of an order: `bash bin/price.sh latte 2`'
commit "docs: explain how to run price.sh"                                            # 4
put bin/backup.sh '#!/usr/bin/env bash
# backup.sh - archive the Brewbase data directory
set -euo pipefail
src=${BREWBASE_DATA:-/srv/brewbase/data}
dest=${BREWBASE_BACKUPS:-/var/backups/brewbase}
tar -czf $dest/brewbase-$(date +%F).tar.gz $src'
commit "feat(backup): add backup script"                                              # 5
put bin/healthcheck.sh '#!/usr/bin/env bash
# healthcheck.sh - exit 0 when the Brewbase API answers
set -euo pipefail
curl -fsS --max-time 5 "${BREWBASE_URL:-http://localhost:8080}/healthz" >/dev/null'
commit "feat(healthcheck): add healthcheck script"                                    # 6
put .gitignore '*.log
*.tmp'
commit "chore: ignore logs and temporary files"                                       # 7
add config/menu.csv 'masala-chai,90'
commit "feat(menu): add masala chai"                                                  # 8
put docs/runbook.md '# brewbase-ops runbook

## Backups
Run `bin/backup.sh` nightly.'
commit "docs(runbook): add runbook skeleton"                                          # 9
put bin/backup.sh '#!/usr/bin/env bash
# backup.sh - archive the Brewbase data directory
set -euo pipefail
src=${BREWBASE_DATA:-/srv/brewbase/data}
dest=${BREWBASE_BACKUPS:-/var/backups/brewbase}
tar -czf "$dest/brewbase-$(date +%F).tar.gz" "$src"'
commit "fix(backup): quote paths with spaces"                                         # 10
at "$when"; g tag -a v1.0.0 -m "brewbase-ops 1.0.0"
g push -q origin main v1.0.0

i=11
while ((i <= 44)); do
  case $i in
    31) sed -i.bak -e 's/^# GST is 5%; round half up to whole rupees$/# GST is 5%/' \
                   -e 's|^tax=$(( (subtotal \* 5 + 50) / 100 ))$|tax=$(( subtotal * 5 / 100 ))|' bin/price.sh
        rm -f bin/price.sh.bak
        commit "refactor(price): simplify tax arithmetic" ;;
    38) put config/deploy.env "# staging deployment settings
BREWBASE_URL=https://staging.brewbase.example
BREWBASE_API_TOKEN=$TOKEN"
        commit "chore(deploy): add staging deploy settings" ;;
    40) put config/deploy.env '# staging deployment settings
BREWBASE_URL=https://staging.brewbase.example
# the token comes from the environment of the deploy job
BREWBASE_API_TOKEN=${BREWBASE_API_TOKEN:?set it in the deploy job}'
        commit "fix(deploy): read the API token from the environment" ;;
    44) sed -i.bak '3a\
if [[ $# -ne 2 ]]; then\
  echo "usage: price.sh ITEM QTY" >&2\
  exit 64\
fi' bin/price.sh
        rm -f bin/price.sh.bak
        commit "feat(price): print usage when arguments are missing" ;;
    *)  case $((i % 4)) in
          0) add docs/runbook.md "- Shift note $i: checked backups and healthcheck."
             commit "docs(runbook): add shift note $i" ;;
          1) add config/menu.csv "seasonal-$i,$((100 + i))"
             commit "feat(menu): add seasonal item $i" ;;
          2) add CHANGELOG.md "- Change $i recorded."
             commit "docs(changelog): record change $i" ;;
          3) add config/healthcheck.conf "check_$i=enabled"
             commit "chore(healthcheck): enable check $i" ;;
        esac ;;
  esac
  if ((i == 30)); then g push -q origin main; fi
  if ((i == 36)); then          # a feature branch that was never pushed
    g switch -q -c feature/loyalty-points
    put config/loyalty.csv 'tier,points_per_100_inr
regular,1
gold,2'
    commit "feat(loyalty): add points table"
    put bin/loyalty.sh '#!/usr/bin/env bash
# loyalty.sh TIER TOTAL - points earned for an order total in rupees
set -euo pipefail
rate=$(awk -F, -v t="$1" '"'"'$1 == t {print $2}'"'"' "$(dirname "$0")/../config/loyalty.csv")
echo $(( $2 / 100 * rate ))'
    commit "feat(loyalty): award points per 100 rupees"
    put docs/loyalty.md '# Loyalty points

Regular customers earn 1 point per 100 rupees, gold customers 2.'
    commit "docs(loyalty): explain points"
    at "$when"; g switch -q main
  fi
  i=$((i + 1))
done
g push -q origin main                                                                 # shared main = commit 44

# Two days of local, unpushed work (9-10 November)
when=1794198600
put bin/healthcheck.sh '#!/usr/bin/env bash
# healthcheck.sh - exit 0 when the Brewbase API answers and the data disk has space
set -euo pipefail
curl -fsS --max-time 5 "${BREWBASE_URL:-http://localhost:8080}/healthz" >/dev/null
used=$(df --output=pcent "${BREWBASE_DATA:-/srv/brewbase/data}" | tail -n 1 | tr -dc 0-9)
echo "data disk ${used}% used"'
commit "feat(healthcheck): report data disk usage"                                    # 45
add bin/healthcheck.sh 'if (( used > 90 )); then exit 2; fi'
commit "feat(healthcheck): exit 2 when the data disk is above 90%"                    # 46
add docs/runbook.md '
## Disk alerts
healthcheck.sh exits 2 above 90% disk use: free space before the next backup.'
commit "docs(runbook): add disk alert section"                                        # 47
when=$((when + 86400 - 5 * 18000))
put config/backup.conf 'retention_days=14'
commit "feat(backup): keep backups for 14 days"                                       # 48
put tests/healthcheck-smoke.sh '#!/usr/bin/env bash
# smoke test: the script exists and is valid Bash
bash -n bin/healthcheck.sh && echo "healthcheck.sh syntax ok"'
commit "test(healthcheck): add a syntax smoke test"                                   # 49
add CHANGELOG.md '
## Unreleased
- healthcheck reports disk usage and alerts above 90%
- backups kept for 14 days'
commit "docs(changelog): prepare notes for 1.1.0"                                     # 50

# ---------------------------------------------------------------- the bad day (11 November)
at 1794372300
g branch -D feature/loyalty-points >/dev/null             # "tidying up old branches"
g reset -q --hard origin/main                              # "syncing with the server" - two days of work gone
mkdir -p debug
printf 'trace of price.sh latte 2\n' > debug/price-trace.txt
printf 'old copy\n' > bin/price.sh.orig
printf 'run output\n' > run.log                           # ignored by .gitignore; git clean -fd keeps it
unset GIT_AUTHOR_DATE GIT_COMMITTER_DATE GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL

cat <<EOF

=== Ticket BB-3107 (Priority 1) ======================================================
"Rough day. (1) I ran 'git reset --hard origin/main' to sync and my last two days of
 commits on main are gone - healthcheck disk alerts, backup retention, changelog.
 (2) I also deleted feature/loyalty-points while tidying up; it was never pushed.
 (3) Finance says order totals are off by a rupee on some orders since 'a while ago'.
 (4) Security noticed a staging API token in our shared repository history, even
 though someone 'removed' it in a later commit. Please sort it all out and push.
 Lose nothing, and write up what you did in incident-note.md next to the clone."
========================================================================================
Your clone:          $WORK/brewbase-ops
Shared repository:   $WORK/shared.git   (plays the role of the team's server)
Regression test:     cd $WORK/brewbase-ops && bash ../tools/test-price.sh
When you think it is fixed:  bash check.sh   (from the lab folder)
EOF
