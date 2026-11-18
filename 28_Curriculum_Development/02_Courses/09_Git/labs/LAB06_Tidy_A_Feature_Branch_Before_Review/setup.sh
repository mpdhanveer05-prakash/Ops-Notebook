#!/usr/bin/env bash
# C09-LAB06 setup: builds ~/c09-lab06/brewbase-ops with an updated main, a release/1.4 branch and a messy
# nine-commit feature branch (feature/menu-backup). Re-running rebuilds it from scratch (your work is lost).
#   C09_LAB06_DIR=/some/dir   build somewhere else (default: $HOME/c09-lab06)
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="${C09_LAB06_DIR:-$HOME/c09-lab06}"
repo="$work/brewbase-ops"
# shellcheck source=files/content.sh
. "$here/files/content.sh"

if [[ -e $work && ! -e $work/.c09-lab06 ]]; then
  echo "FAIL $work exists but was not created by this lab; move it away first." >&2
  exit 1
fi
rm -rf -- "$work"
mkdir -p "$work"
: > "$work/.c09-lab06"

g() { git -C "$repo" -c commit.gpgsign=false -c core.autocrlf=false "$@"; }
# commit_as WHO MESSAGE: stage everything and commit as a teammate (independent of your own Git identity)
commit_as() {
  local name email
  case $1 in
    ravi) name="Ravi Kumar"; email=ravi@brewbase.example ;;
    *)    name="Asha Rao";   email=asha@brewbase.example ;;
  esac
  g add -A
  GIT_AUTHOR_NAME=$name GIT_AUTHOR_EMAIL=$email GIT_COMMITTER_NAME=$name GIT_COMMITTER_EMAIL=$email \
    g commit -q -m "$2"
}
w() { mkdir -p "$(dirname "$repo/$1")"; cat > "$repo/$1"; }   # w PATH < content

git init -q -b main "$repo"
# --- main ------------------------------------------------------------------------------------------
printf '* text=auto eol=lf\n' | w .gitattributes
readme_base | sed '/^## Configuration/,$d' | sed '$d' | w README.md
healthcheck 2 | w scripts/healthcheck.sh
ops_conf no | w config/ops.conf
chmod +x "$repo"/scripts/*.sh
commit_as ravi "chore: start brewbase-ops"
rotate_logs | w scripts/rotate-logs.sh; chmod +x "$repo/scripts/rotate-logs.sh"
readme_base | sed '/^## Configuration/,$d' | sed '$d' | w README.md
commit_as ravi "feat(rotate): add log rotation script"
g branch release/1.4
readme_base | w README.md
commit_as ravi "docs: describe the configuration file"
g switch -q -c feature/menu-backup
# --- the messy feature branch (nine commits) --------------------------------------------------------
readme_with copys "$row_backup" | w README.md
commit_as asha "docs: add menu-backup to the README"
backup_menu 1 0 0 0 | w scripts/backup-menu.sh; chmod +x "$repo/scripts/backup-menu.sh"
commit_as asha "feat(backup): add menu backup script"
backup_menu 1 1 1 0 | w scripts/backup-menu.sh
commit_as asha "wip"
backup_menu 1 1 1 1 | w scripts/backup-menu.sh
commit_as asha "debug: list the backup directory"
backup_menu 0 1 1 1 | w scripts/backup-menu.sh
commit_as asha "fixup! feat(backup): add menu backup script"
healthcheck 5 | w scripts/healthcheck.sh
commit_as asha "fix(healthcheck): raise the curl timeout to 5 seconds"
backup_menu 0 1 1 0 | w scripts/backup-menu.sh
commit_as asha "remove debug"
readme_with copies "$row_backup" | w README.md
commit_as asha "fixup! docs: add menu-backup to the README"
backup_menu 0 1 0 0 | w scripts/backup-menu.sh
commit_as asha "typo"
# --- meanwhile, main moves on -----------------------------------------------------------------------
g switch -q main
disk_report | w scripts/disk-report.sh; chmod +x "$repo/scripts/disk-report.sh"
readme_with none "$row_disk" | w README.md
commit_as ravi "feat(disk): add disk usage report"
ops_conf yes | w config/ops.conf
commit_as ravi "chore(config): add the backup directory setting"
g switch -q feature/menu-backup

{
  echo "main=$(g rev-parse main)"
  echo "release=$(g rev-parse release/1.4)"
  echo "feature=$(g rev-parse feature/menu-backup)"
} > "$work/.c09-lab06"

cat <<TXT

=== Review request from Ravi ==========================================================
"Before I review feature/menu-backup, please rebase it on the current main and tidy it
 into exactly three commits, in this order:
   1. fix(healthcheck): raise the curl timeout to 5 seconds
   2. feat(backup): add menu backup script
   3. docs(readme): list the menu backup script
 No wip, debug or typo commits. And the healthcheck fix is needed on release/1.4 too:
 cherry-pick just that commit there (with -x, so we can trace it)."
=========================================================================================
Repository: $repo   (you are on feature/menu-backup)
Look first:  git -C "$repo" log --oneline --graph --all
When done:   bash check.sh
TXT
