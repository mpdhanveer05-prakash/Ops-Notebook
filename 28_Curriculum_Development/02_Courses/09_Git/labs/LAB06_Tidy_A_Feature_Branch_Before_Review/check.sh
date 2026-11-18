#!/usr/bin/env bash
# C09-LAB06 check: is feature/menu-backup rebased and tidy, and does release/1.4 carry exactly the one fix?
# Reads the repository only; prints PASS/FAIL lines and exits 1 if anything fails.
#   bash check.sh            check the lab
#   bash check.sh --cleaned  check that cleanup.sh removed the lab directory
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="${C09_LAB06_DIR:-$HOME/c09-lab06}"
repo="$work/brewbase-ops"
# shellcheck source=files/content.sh
. "$here/files/content.sh"

if [[ "${1:-}" == --cleaned ]]; then
  if [[ -e $work ]]; then echo "FAIL $work still exists"; exit 1; fi
  echo "PASS $work removed"; exit 0
fi
[[ -f $work/.c09-lab06 && -d $repo/.git ]] || { echo "FAIL $repo not found: run setup.sh first"; exit 1; }
# shellcheck disable=SC1091
. "$work/.c09-lab06"   # main=, release=, feature= (the commit IDs setup.sh created)

fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
g() { git -C "$repo" "$@"; }
blob() { g show "$1" 2>/dev/null | tr -d '\r' || true; }   # file content at a revision, LF endings
sum() { md5sum | cut -d' ' -f1; }
fix_subject="fix(healthcheck): raise the curl timeout to 5 seconds"

# 0. nothing half-finished
gitdir=$(g rev-parse --absolute-git-dir)
if [[ -d $gitdir/rebase-merge || -d $gitdir/rebase-apply ]]; then
  fail "a rebase is still in progress: finish it (git rebase --continue) or abort it (git rebase --abort)"
else
  pass "no rebase in progress"
fi
if [[ -f $gitdir/CHERRY_PICK_HEAD ]]; then fail "a cherry-pick is still in progress (git cherry-pick --continue or --abort)"; else pass "no cherry-pick in progress"; fi

# 1. main untouched
if [[ $(g rev-parse main) == "$main" ]]; then
  pass "main is unchanged (${main:0:7})"
else
  fail "main moved from ${main:0:7} to $(g rev-parse --short main): main must not be rewritten or merged into"
fi

# 2. feature is based on the current main
if ! g rev-parse -q --verify feature/menu-backup >/dev/null; then
  fail "branch feature/menu-backup no longer exists"
else
  base=$(g merge-base main feature/menu-backup)
  if [[ $base == "$main" ]]; then pass "feature/menu-backup starts at the tip of main"; else fail "feature/menu-backup is not rebased onto main (merge base ${base:0:7}, main ${main:0:7})"; fi
  merges=$(g rev-list --merges main..feature/menu-backup | wc -l)
  if [[ $merges -eq 0 ]]; then pass "no merge commits on the feature branch"; else fail "$merges merge commit(s) on the feature branch: rebase, do not merge main in"; fi

  # 3. exactly three commits with the requested subjects, in order
  mapfile -t subjects < <(g log --reverse --format=%s main..feature/menu-backup)
  want=("$fix_subject" "feat(backup): add menu backup script" "docs(readme): list the menu backup script")
  if [[ ${#subjects[@]} -eq 3 ]]; then
    pass "feature/menu-backup has exactly 3 commits on top of main"
  else
    fail "feature/menu-backup has ${#subjects[@]} commits on top of main (want 3): $(printf '[%s] ' "${subjects[@]}")"
  fi
  for i in 0 1 2; do
    if [[ "${subjects[$i]:-}" == "${want[$i]}" ]]; then pass "commit $((i + 1)) is '${want[$i]}'"; else fail "commit $((i + 1)) is '${subjects[$i]:-<missing>}', want '${want[$i]}'"; fi
  done

  # 4. each commit touches only its own file
  mapfile -t ids < <(g rev-list --reverse main..feature/menu-backup)
  files=("scripts/healthcheck.sh" "scripts/backup-menu.sh" "README.md")
  for i in 0 1 2; do
    [[ -n ${ids[$i]:-} ]] || continue
    changed=$(g diff-tree --no-commit-id --name-only -r "${ids[$i]}" | tr '\n' ' ')
    if [[ ${changed% } == "${files[$i]}" ]]; then pass "commit $((i + 1)) changes only ${files[$i]}"; else fail "commit $((i + 1)) changes: ${changed% } (want only ${files[$i]})"; fi
  done

  # 5. final content
  if [[ $(blob feature/menu-backup:scripts/backup-menu.sh | sum) == $(backup_menu 0 1 0 0 | sum) ]]; then
    pass "scripts/backup-menu.sh is the finished script (retention, typos fixed, no debug line)"
  else
    fail "scripts/backup-menu.sh differs from the finished script: compare with git diff $feature feature/menu-backup -- scripts/backup-menu.sh"
  fi
  if [[ $(blob feature/menu-backup:scripts/healthcheck.sh | sum) == $(healthcheck 5 | sum) ]]; then
    pass "scripts/healthcheck.sh has the 5-second timeout"
  else
    fail "scripts/healthcheck.sh does not match the fix (--max-time 5)"
  fi
  readme=$(blob feature/menu-backup:README.md | sum)
  if [[ $readme == $(readme_with copies "$row_disk" "$row_backup" | sum) || $readme == $(readme_with copies "$row_backup" "$row_disk" | sum) ]]; then
    pass "README.md keeps main's disk-report row and adds the backup row and section (conflict resolved, typo fixed)"
  elif blob feature/menu-backup:README.md | grep -qE '^(<{7}|={7}|>{7})'; then
    fail "README.md contains conflict markers"
  else
    fail "README.md is not main's README plus the backup row and the 'Menu backups' section (check both table rows and the word 'copies')"
  fi
  if blob feature/menu-backup:scripts/disk-report.sh | grep -q 'disk-report.sh' && [[ $(blob feature/menu-backup:config/ops.conf | sum) == $(ops_conf yes | sum) ]]; then
    pass "main's newer work (disk-report.sh, backup_dir setting) is on the feature branch"
  else
    fail "main's newer files are missing or changed on the feature branch"
  fi
fi

# 6. release/1.4 got exactly the healthcheck fix, cherry-picked with -x
if ! g rev-parse -q --verify release/1.4 >/dev/null; then
  fail "branch release/1.4 no longer exists"
else
  n=$(g rev-list --count "$release"..release/1.4)
  if g merge-base --is-ancestor "$release" release/1.4 && [[ $n -eq 1 ]]; then
    pass "release/1.4 has exactly one new commit"
    tip=$(g rev-parse release/1.4)
    changed=$(g diff-tree --no-commit-id --name-only -r "$tip" | tr '\n' ' ')
    if [[ ${changed% } == scripts/healthcheck.sh && $(blob release/1.4:scripts/healthcheck.sh | sum) == $(healthcheck 5 | sum) ]]; then
      pass "the release commit is the healthcheck fix and nothing else"
    else
      fail "the release commit changes: ${changed% } (want only the healthcheck fix)"
    fi
    if [[ $(g log -1 --format=%s "$tip") == "$fix_subject" ]]; then pass "the release commit keeps the subject '$fix_subject'"; else fail "the release commit subject is '$(g log -1 --format=%s "$tip")'"; fi
    src=$(g log -1 --format=%B "$tip" | sed -n 's/^(cherry picked from commit \([0-9a-f]\{7,64\}\))$/\1/p' | tail -n1)
    if [[ -n $src ]] && [[ $(g log -1 --format=%s "$src" 2>/dev/null) == "$fix_subject" ]]; then
      pass "its message records '(cherry picked from commit ${src:0:7})' (git cherry-pick -x)"
    else
      fail "the release commit message has no '(cherry picked from commit ...)' line naming the fix: use git cherry-pick -x"
    fi
  else
    fail "release/1.4 should be its original tip ${release:0:7} plus one commit (found $n new, or the old tip was rewritten)"
  fi
fi

if (( fails > 0 )); then echo "RESULT: $fails check(s) failed"; exit 1; fi
echo "RESULT: all checks passed"
