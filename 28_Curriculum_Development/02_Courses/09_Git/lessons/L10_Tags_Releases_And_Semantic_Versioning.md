---
id: C09-L10
course: C09
module: C09-M4
title: Tags, releases and semantic versioning
level: intermediate
type: hands-on
estimated_minutes: 105
prerequisites: [C09-L09]
environment: local
cost: "Free"
tools: ["Git 2.4x", "gh CLI (optional for GitHub Releases)"]
diagrams: [C09-D10]
labs: [C09-LAB10]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Tags, releases and semantic versioning

## 1. Lesson introduction

A tag is Git's way of marking a specific commit as significant — usually a release. Unlike a branch pointer, a tag does not move when new commits are added. When someone asks "what code ran in production last Tuesday?", the answer should be a tag, not "I think it was around commit `abc1234`".

Semantic Versioning gives tags meaning: `v1.2.3` says exactly how much changed from `v1.2.2`. Combined with Conventional Commits, the version number can even be derived automatically from the commit messages.

This lesson covers creating and pushing annotated tags, applying Semantic Versioning 2.0.0, publishing releases on GitHub and GitLab, and maintaining a release branch for hotfixes while main moves forward.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Use branches, merge and push to a remote | [C09-L07](L07_Remotes_Clone_Fetch_Pull_And_Push.md) |
| Create pull requests and understand merge methods | [C09-L09](L09_Pull_Requests_Merge_Requests_And_Code_Review.md) |

**Self-check:** What is the difference between a lightweight tag and an annotated tag?

## 3. Learning objectives

After this lesson you will be able to:

1. **Create, list, push and delete** lightweight and annotated tags.
2. **Apply** Semantic Versioning 2.0.0 rules to decide the next version.
3. **Generate** a changelog from Conventional Commits and publish a release.
4. **Maintain** a patch release on a release branch while main moves on.

## 4. Conceptual explanation

### 4.1 Lightweight versus annotated tags

A **lightweight tag** is a named pointer to a commit, nothing more. `git tag v1.0.0` creates one. It has no message, no tagger, no date of its own.

An **annotated tag** is stored as a full Git object with a tagger name, email, date and message. `git tag -a v1.0.0 -m "Release v1.0.0"` creates one. Use annotated tags for releases because:

- They appear in `git describe` output.
- Platforms (GitHub, GitLab) create release pages from them.
- Signing (GPG or SSH) requires an annotated tag.
- They record *who* tagged and *when*, separately from the commit author.

### 4.2 Tag operations

```bash
git tag                           # list all tags
git tag -l "v1.*"                 # list matching pattern
git tag -a v1.0.0 -m "Release"   # create annotated tag at HEAD
git tag -a v1.0.0 abc1234 -m ""  # tag a specific commit
git show v1.0.0                   # show tag object and commit
git push origin v1.0.0            # push one tag
git push origin --tags            # push all tags (use sparingly)
git push origin :refs/tags/v1.0.0 # delete a remote tag
git tag -d v1.0.0                 # delete a local tag
git describe --tags               # describe current commit relative to nearest tag
```

### 4.3 Semantic Versioning 2.0.0

Format: `MAJOR.MINOR.PATCH` (e.g. `1.4.2`).

| When to increment | Example change |
|---|---|
| **MAJOR**: incompatible API change | Removing a parameter from the orders API endpoint |
| **MINOR**: backwards-compatible new functionality | Adding a new `/api/metrics` endpoint |
| **PATCH**: backwards-compatible bug fix | Fixing a timeout that caused spurious errors |

Rules:
- `0.y.z` is initial development; anything may change without bumping MAJOR.
- Pre-release: append `-rc.1`, `-beta.2` (e.g. `1.0.0-rc.1`). Lower precedence than the release.
- Build metadata: append `+build.42` (e.g. `1.0.0+build.42`). Ignored in precedence.
- Once released, a version is immutable. If you have to fix it, release a new version.

### 4.4 Conventional Commits and version decisions

With Conventional Commits (C09-L02 intro, C09-L13 enforcement):

| Commit type | Version bump |
|---|---|
| `fix:` | PATCH |
| `feat:` | MINOR |
| `feat!:` or `BREAKING CHANGE:` in footer | MAJOR |
| `docs:`, `chore:`, `refactor:` with no BREAKING CHANGE | No bump (unless team decides otherwise) |

Tools such as `release-please` and `semantic-release` read the commit log since the last tag and compute the next version automatically.

### 4.5 Release branches and hotfixes

```text
main: ──A──B──C (v1.0.0)──D──E──F (v1.1.0)──G──H
                 \
         release/1.0: ──X (v1.0.1)──Y (v1.0.2)
```

When a critical bug is found in v1.0.0:

1. Create `release/1.0` from the `v1.0.0` tag (or it already exists).
2. Fix the bug on `release/1.0` (or cherry-pick the fix from main).
3. Tag `v1.0.1` on `release/1.0`.
4. Cherry-pick the fix onto `main` so it is not lost.

### Key terms

| Term | Meaning |
|---|---|
| Annotated tag | A Git object with tagger, date, message; the correct type for releases |
| SemVer | Semantic Versioning 2.0.0: MAJOR.MINOR.PATCH with defined increment rules |
| Pre-release | A version suffix like `-rc.1` indicating the release is not yet final |
| Release branch | A long-lived branch for patching a released version while main continues |
| `git describe` | Prints the nearest tag plus commits since it, e.g. `v1.0.0-3-gabc1234` |

## 5. Architecture and working principles

### 5.1 Release branch and hotfix flow

```mermaid
%% C09-D10 Release branch and hotfix flow with tags
gitGraph
   commit id: "A"
   commit id: "B"
   commit id: "v1.0.0" tag: "v1.0.0"
   branch release/1.0
   checkout release/1.0
   commit id: "hotfix"
   commit id: "v1.0.1" tag: "v1.0.1"
   checkout main
   commit id: "C"
   commit id: "v1.1.0" tag: "v1.1.0"
   merge release/1.0 id: "cherry-pick"
```

*Figure C09-D10: main carries v1.1.0 development while release/1.0 receives a hotfix tagged v1.0.1. The fix is brought back to main via cherry-pick.*

Tags are immutable: `v1.0.0` always points at the same commit regardless of what happens on main or any branch. This is why releases use tags rather than branch names.

## 6. Real-world engineering examples

**The forgotten patch.** A startup tagged `v2.3.0` on main, started work on v2.4.0, and two weeks later discovered a security issue in v2.3.0. They had no release branch. The options were: backport to a new branch from the tag (which they did, calling it `release/2.3`) or ship v2.4.0 early with only the fix (which was not ready). They created `release/2.3`, patched it, tagged `v2.3.1` and cherry-picked onto main. The lesson: create release branches at every minor version even if you do not expect to need them.

**Version confusion in a job interview.** A candidate said their previous product "used semantic versioning". The interviewer asked what MINOR versus PATCH meant in practice. The candidate could not explain. The intern who knew SemVer and could point to a commit that bumped MAJOR and explain why was hired instead. SemVer is a small body of knowledge worth memorising.

## 7. Technical demonstration

### 7.1 Create and push an annotated tag

```bash
cd ~/brewbase-ops
git log --oneline -5
git tag -a v1.0.0 -m "Release v1.0.0: initial production deployment"
git show v1.0.0
git push origin v1.0.0
```

```text
tag v1.0.0
Tagger: Asha Rao <asha.rao@example.com>
Date:   Tue Nov 18 09:00:00 2026 +0530

Release v1.0.0: initial production deployment

commit abc1234...
```

### 7.2 Decide the next version

Given these commits since v1.0.0:

```text
feat(orders-api): add retry count      ← MINOR bump
fix(config): correct timeout value     ← PATCH
docs: update README                    ← no bump
```

The highest change type is `feat:`, so the next version is `v1.1.0`.

```bash
git tag -a v1.1.0 -m "Release v1.1.0: add retry and fix timeout"
git push origin v1.1.0
```

### 7.3 Hotfix on a release branch

```bash
git switch -c release/1.0 v1.0.0   # create branch from tag
# fix the bug
git commit -m "fix(orders-api): patch timeout regression"
git tag -a v1.0.1 -m "Hotfix v1.0.1: timeout regression"
git push origin release/1.0 v1.0.1

# cherry-pick onto main
HASH=$(git log --oneline -1 release/1.0 | awk '{print $1}')
git switch main
git cherry-pick -x "$HASH"
git push origin main
```

### 7.4 Generate a changelog skeleton from git log

```bash
git log v1.0.0..v1.1.0 --oneline --format="- %s" | grep -E "^- (feat|fix)"
```

```text
- feat(orders-api): add retry count
- fix(config): correct timeout value
```

Paste into a `CHANGELOG.md` under a `## [1.1.0] - 2026-11-18` heading.

## 8. Hands-on lab

The full lab is in [`../labs/LAB10_Ship_V1_Then_A_Hotfix/README.md`](../labs/LAB10_Ship_V1_Then_A_Hotfix/README.md).

- **Objective:** decide versions for three provided change sets, tag v1.0.0 with a generated changelog, start v1.1.0 work on main, fix a bug on release/1.0, tag v1.0.1 and bring the fix back to main.
- **Environment:** local; free; 35–50 minutes.
- **Validation:** checker verifies tag types, tag targets, version decisions and that main contains the fix.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Tag not visible on remote | Tag created but not pushed | `git push origin v1.0.0` or `git push origin --tags` |
| Platform shows no release page for a tag | Lightweight tag used instead of annotated | Delete the tag and recreate with `git tag -a` |
| `git describe` returns "no tags can describe" | No annotated tags reachable from HEAD | Tags must be annotated and pushed; `git fetch --tags` to get remote tags |
| Wrong MAJOR increment | BREAKING CHANGE missed in a commit | Review all commits since last tag with `git log <prev>..HEAD --oneline` |
| `v1.0.1` tagged on wrong commit | Tagged HEAD instead of the hotfix commit | `git tag -d v1.0.1`, push delete, retag: `git tag -a v1.0.1 <correct-hash>` |

## 10. Best practices

- **Always use annotated tags for releases.** Lightweight tags are for personal bookmarks.
- **Follow SemVer strictly.** A patch release that breaks the API erodes trust in the version number.
- **Tag before changing anything.** Tag the final commit, not a "release preparation" commit that just bumped the version number.
- **Push tags explicitly** (`git push origin v1.0.0`) rather than `--tags` which pushes all local tags including unfinished ones.
- **Create release branches at every MINOR release** even if no hotfix is expected.
- **Document your version policy** in CONTRIBUTING.md so contributors know what commit type triggers which bump.

## 11. Knowledge check

1. **(Multiple choice)** An annotated tag differs from a lightweight tag because:
   a) It moves when new commits are added. *b) It is stored as a Git object with a tagger, date and message. c) It is only visible on the platform, not in the local repository. d) It requires a GPG key.
   - Correct: **b**

2. **(Multiple choice)** Under SemVer, adding a new optional parameter to an existing API endpoint requires:
   a) A MAJOR bump. *b) A MINOR bump. c) A PATCH bump. d) No version change.
   - Correct: **b**

3. **(Multiple choice)** A commit message `feat!: redesign auth API` triggers:
   a) A PATCH bump. b) A MINOR bump. *c) A MAJOR bump. d) No version change.
   - Correct: **c**

4. **(Multiple choice)** `git push origin --tags` should be used cautiously because:
   a) It is slower than pushing individual tags. *b) It pushes all local tags, including unfinished or private ones. c) It requires force-push permissions. d) It deletes remote tags not in the local repository.
   - Correct: **b**

5. **(Multiple choice)** A `release/1.3` branch exists. A critical bug is found in v1.3.0. The correct sequence is:
   a) Commit the fix on main, tag v1.4.0. b) Delete v1.3.0 and release v1.3.1 from main. *c) Commit the fix on `release/1.3`, tag v1.3.1, cherry-pick to main. d) Create a new repository for the hotfix.
   - Correct: **c**

6. **(Practical)** Write the command to create an annotated tag `v2.0.0` with message "Major release: redesigned API" on the current HEAD.
   - `git tag -a v2.0.0 -m "Major release: redesigned API"`

7. **(Scenario)** `git describe --tags` returns `v1.2.0-5-gabc1234`. What does each part mean?
   - `v1.2.0`: the nearest annotated tag reachable from HEAD. `5`: the number of commits since that tag. `g`: prefix meaning "git". `abc1234`: the abbreviated hash of the current commit. Together: "5 commits after v1.2.0, at commit abc1234".

8. **(Practical)** Write the command to delete the remote tag `v1.0.0-rc.1` and the local one.
   - `git tag -d v1.0.0-rc.1 && git push origin :refs/tags/v1.0.0-rc.1`

Answers with explanations: [`../exercises/L10_answers.md`](../exercises/L10_answers.md)

## 12. Practical assignment

**Ship Brewbase v1.0.0 and v1.0.1.** You have a brewbase-ops repository with ten commits. Three sets of change descriptions are provided. For each set, decide the SemVer version it deserves and write your reasoning.

Then:
1. Tag the current HEAD as `v1.0.0` with an annotated tag and a changelog generated from `git log --format`.
2. Add two new commits to main representing v1.1.0 work.
3. Create `release/1.0` from the `v1.0.0` tag.
4. Apply a provided bug fix on `release/1.0`, tag `v1.0.1`.
5. Cherry-pick the fix onto main.
6. Optionally publish the GitHub or GitLab Release page from the tag.

Hints: [`../exercises/L10_hints.md`](../exercises/L10_hints.md) · Solution: [`../exercises/L10_solution.md`](../exercises/L10_solution.md)

## 13. Lesson summary

- **Annotated tags** are stored as Git objects with a tagger, date and message; use them for all releases.
- **Semantic Versioning** (MAJOR.MINOR.PATCH) encodes the nature of change: breaking → MAJOR; new features → MINOR; bug fixes → PATCH.
- **Conventional Commits** map directly to SemVer bumps: `fix:` → PATCH, `feat:` → MINOR, `feat!:` or `BREAKING CHANGE:` → MAJOR.
- **Release branches** allow patching a released version while main continues; always cherry-pick the fix back to main.
- Push tags explicitly (`git push origin v1.0.0`); do not use `--tags` indiscriminately.

## 14. Further learning

Optional. This lesson is complete without these.

- [SemVer 2.0.0 specification](https://semver.org/): the definitive reference.
- [Conventional Commits 1.0.0](https://www.conventionalcommits.org/): the commit message convention.
- [release-please](https://github.com/googleapis/release-please): automates version bumps and changelogs from Conventional Commits.
- [Pro Git chapter 2.6](https://git-scm.com/book/en/v2/Git-Basics-Tagging): complete tagging reference.
