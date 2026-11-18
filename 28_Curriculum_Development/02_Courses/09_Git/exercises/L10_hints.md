# L10 Practical Assignment — Hints

**Hint 1 (SemVer decisions):**
List commits with `git log --oneline`. For each set, find the highest change type: `fix:` → PATCH, `feat:` → MINOR, `feat!:` or `BREAKING CHANGE:` → MAJOR.

**Hint 2 (Changelog):**
`git log --format="- %s" | grep -E "^- (feat|fix)"` extracts conventional commit lines. Add a header `## [1.0.0] - $(date +%Y-%m-%d)` and paste into `CHANGELOG.md`.

**Hint 3 (Release branch):**
`git switch -c release/1.0 v1.0.0` creates the branch starting at the v1.0.0 tag.

**Hint 4 (Hotfix):**
Commit the fix on `release/1.0`, tag: `git tag -a v1.0.1 -m "Hotfix"`, push branch and tag: `git push origin release/1.0 v1.0.1`. Then: `git switch main && git cherry-pick -x <hash>`.
