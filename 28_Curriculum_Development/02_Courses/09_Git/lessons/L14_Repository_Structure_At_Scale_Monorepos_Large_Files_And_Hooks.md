---
id: C09-L14
course: C09
module: C09-M5
title: Repository structure at scale - monorepos, large files and hooks
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C09-L12]
environment: local
cost: "Free"
tools: ["Git 2.4x", "git-lfs", "pre-commit framework", "ShellCheck", "yamllint"]
diagrams: [C09-D13]
labs: [C09-LAB14]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Repository structure at scale - monorepos, large files and hooks

## 1. Lesson introduction

A repository that works fine at 100 commits may clone slowly at 100,000 commits. A repository with five services may be a monorepo or five separate repositories. A repository with binary assets may bloat every developer's disk. And a repository where nobody remembers to run the linter before pushing leads to review comments about whitespace instead of logic.

This lesson addresses all four concerns: monorepo versus polyrepo trade-offs, submodules for shared code, techniques that make large repositories fast to work with, and client-side hooks with the pre-commit framework.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Understand branches, remotes and push | [C09-L07](L07_Remotes_Clone_Fetch_Pull_And_Push.md) |
| Choose a branching strategy | [C09-L12](L12_Branching_Strategies.md) |

**Self-check:** What is a Git submodule and what problem does it solve?

## 3. Learning objectives

After this lesson you will be able to:

1. **Compare** monorepo and polyrepo approaches and recommend one for a described organisation.
2. **Add and update** a Git submodule and explain the detached HEAD issue.
3. **Speed up** large-repository operations with shallow, partial clones and sparse checkout.
4. **Store** large binaries with Git LFS and install quality hooks with the pre-commit framework.

## 4. Conceptual explanation

### 4.1 Monorepo versus polyrepo

A **monorepo** holds multiple services or packages in one repository. A **polyrepo** (also multi-repo) uses one repository per service.

| Concern | Monorepo | Polyrepo |
|---|---|---|
| Cross-service changes | One PR changes multiple services atomically | Requires coordinated PRs across repositories |
| CI scope | CI must scope to changed paths or runs for everything | CI always runs only for one service |
| Access control | Harder (everyone can read all services) | Easy (per-repository permissions) |
| Dependency versions | Shared; easier to keep consistent | Independent; easier to drift |
| Tooling | Needs build caching and path filtering (Nx, Turborepo, Bazel) | Standard per-service CI |
| Brewbase use | A single `brewbase` repo could hold all services | Five separate repos: `orders-api`, `inventory-api`, etc. |

Neither is universally correct. Many large companies (Google, Meta) use monorepos at extreme scale with custom tooling. Many startups use polyrepos because the overhead of monorepo tooling is not worth it at their scale.

### 4.2 Submodules

A **submodule** is a pointer from one repository to a specific commit in another. Use it to share a library, a tool or a configuration set between repositories.

```bash
git submodule add https://github.com/org/shared-lib.git lib/shared
git submodule update --init --recursive   # initialise and fetch on clone
```

**The detached HEAD trap.** Cloning a repository with submodules leaves each submodule's HEAD detached at the recorded commit. If you edit files inside a submodule without first switching to a branch, your commits are dangling. Always `git switch -c branch-name` or `git switch main` inside a submodule before committing.

### 4.3 Shallow and partial clones

**Shallow clone** (`--depth N`): only the last N commits. Fast for CI pipelines that only need the current state.

```bash
git clone --depth 1 git@github.com:org/repo.git
```

**Partial clone** (`--filter=blob:none`): clone the commit graph and trees without downloading file contents until needed.

```bash
git clone --filter=blob:none git@github.com:org/repo.git
```

**Sparse checkout**: work in a subset of the directory tree.

```bash
git sparse-checkout init --cone
git sparse-checkout set services/orders-api
```

Partial clone and sparse checkout together: download only the metadata for the repository, then only the files for one service. For a repository with 5,000 commits and five services, this can reduce clone time from minutes to seconds and disk use from gigabytes to megabytes.

### 4.4 Git LFS

**Git Large File Storage (LFS)** stores large binary files (images, videos, model weights, test fixtures) on a separate server and replaces them in the repository with small pointer files.

```bash
git lfs install                            # one-time per machine
git lfs track "*.png" "*.jpg" "*.psd"     # write rules to .gitattributes
git add .gitattributes && git commit -m "chore: track images with LFS"
# subsequent adds of matching files go to LFS automatically
```

Platforms (GitHub, GitLab, Bitbucket Cloud) host LFS storage. Free tiers have storage quotas; check the platform pricing.

### 4.5 Client-side hooks and the pre-commit framework

Git hooks are scripts in `.git/hooks/` that run at specific points (pre-commit, commit-msg, pre-push, etc.). The problem with hooks in `.git/hooks/` is that they are not shared by cloning.

**The pre-commit framework** (`pre-commit.com`) solves this:
- Configuration lives in `.pre-commit-config.yaml` (committed to the repository).
- Each developer installs it once: `pip install pre-commit && pre-commit install`.
- Hooks run automatically on `git commit`.
- Hooks are versioned and reproducible.

```yaml
# .pre-commit-config.yaml
repos:
  - repo: https://github.com/koalaman/shellcheck-precommit
    rev: v0.9.0
    hooks:
      - id: shellcheck
  - repo: https://github.com/adrienverge/yamllint
    rev: v1.33.0
    hooks:
      - id: yamllint
  - repo: https://github.com/pre-commit/pre-commit-hooks
    rev: v4.5.0
    hooks:
      - id: trailing-whitespace
      - id: end-of-file-fixer
      - id: check-yaml
```

### Key terms

| Term | Meaning |
|---|---|
| Monorepo | A single repository containing multiple services or packages |
| Polyrepo | One repository per service or package |
| Submodule | A pointer from one repository to a specific commit in another |
| Shallow clone | A clone with only the last N commits |
| Partial clone | A clone that downloads commit metadata without file contents until needed |
| Sparse checkout | Working in a subset of the repository's directory tree |
| Git LFS | Stores large binary files on a separate server; the repository holds pointer files |
| pre-commit | A framework for managing and running client-side hooks defined in a committed YAML file |

## 5. Architecture and working principles

### 5.1 Monorepo versus polyrepo layouts

```mermaid
%% C09-D13 Monorepo vs polyrepo layouts
flowchart LR
    subgraph Monorepo["Monorepo: brewbase/"]
        M_orders["services/orders-api/"]
        M_inv["services/inventory-api/"]
        M_worker["services/worker/"]
        M_shared["libs/shared/"]
        M_infra["infra/terraform/"]
    end
    subgraph Polyrepo["Polyrepo: five repositories"]
        P1["brewbase-orders-api"]
        P2["brewbase-inventory-api"]
        P3["brewbase-worker"]
        P4["brewbase-shared-lib"]
        P5["brewbase-infra"]
    end
```

*Figure C09-D13: a monorepo keeps all services in one repository; a polyrepo uses separate repositories. Shared libraries are either a directory in the monorepo or a separate repository in the polyrepo.*

### 5.2 How partial clone and sparse checkout save disk space

```text
Full clone:          commits + all trees + all blobs = 2.4 GB
Partial clone:       commits + all trees + no blobs until needed = 180 MB
Sparse checkout:     commits + trees for services/orders-api only = 45 MB
```

For a large monorepo where an engineer works on one service, partial clone and sparse checkout reduce the checkout from gigabytes to tens of megabytes. The blobs for other services are fetched on demand when you explicitly check them out.

## 6. Real-world engineering examples

**The monorepo migration.** Brewbase started with five separate repositories. Coordinating a database schema change across `orders-api` and `inventory-api` required two PRs, careful timing and a maintenance window. After migrating to a monorepo, the same change was one PR with an atomic commit that updated both services. The initial migration took three days. The payoff was visible within a month.

**The 40 GB repository.** A game studio pushed every game asset — sprites, audio files, level data — into a Git repository. After two years, `git clone` took 45 minutes and required 40 GB of disk space. Moving assets to Git LFS reduced the repository to 2 GB. Clone time dropped to 90 seconds. The lesson: Git LFS should be configured before the first binary commit, not after two years.

## 7. Technical demonstration

### 7.1 Add a submodule

```bash
mkdir -p ~/c09-mono && cd ~/c09-mono && git init -b main
git submodule add https://github.com/koalaman/shellcheck.git tools/shellcheck
git add .gitmodules tools/shellcheck
git commit -m "chore: add shellcheck as submodule"
git submodule status
```

```text
 abc1234...  tools/shellcheck (v0.9.0-45-gabc1234)
```

After cloning a repository with submodules, initialise them:

```bash
git clone --recurse-submodules <repo>
# or after a plain clone:
git submodule update --init --recursive
```

### 7.2 Sparse checkout

```bash
git clone --no-checkout --filter=blob:none <large-repo-url> ~/sparse-demo
cd ~/sparse-demo
git sparse-checkout init --cone
git sparse-checkout set services/orders-api
git checkout main
du -sh .   # only orders-api contents downloaded
```

### 7.3 Set up pre-commit hooks

```bash
pip install pre-commit
cat > .pre-commit-config.yaml <<'EOF'
repos:
  - repo: https://github.com/pre-commit/pre-commit-hooks
    rev: v4.5.0
    hooks:
      - id: trailing-whitespace
      - id: end-of-file-fixer
      - id: check-yaml
EOF
pre-commit install
echo "hello  " > test.txt && git add test.txt
git commit -m "test: trailing whitespace"
# pre-commit runs and fails, fixing the file
```

```text
Trim Trailing Whitespace.................................................Failed
- hook id: trailing-whitespace
- exit code: 1
- files were modified by this hook
```

## 8. Hands-on lab

The full lab is in [`../labs/LAB14_Make_A_Heavy_Repository_Fast_And_Safe/README.md`](../labs/LAB14_Make_A_Heavy_Repository_Fast_And_Safe/README.md).

- **Objective:** measure full clone time on a provided large repository, apply partial clone and sparse checkout to one service, move binary assets to LFS in a copy, add a submodule, install pre-commit hooks.
- **Environment:** local; free; 50–65 minutes.
- **Validation:** measured before/after clone sizes, working sparse checkout, a commit blocked by a hook.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Submodule shows as "modified" with no changes | The submodule HEAD is ahead or behind the recorded commit | `git submodule update` to bring it to the recorded commit, or update the pointer with `git add <submodule-path> && git commit` |
| LFS pointer files appear as content after clone | LFS not installed or quota exceeded | `git lfs install` on the machine; check LFS quota on the platform |
| Sparse checkout missing files from another directory | Only the specified paths are included | `git sparse-checkout add <path>` or disable with `git sparse-checkout disable` |
| pre-commit hook not running | `pre-commit install` not run after cloning | Run `pre-commit install` once per clone to install the hook into `.git/hooks/` |
| `git clone --depth 1` causes "shallow update not allowed" on push | Shallow clones cannot push history they do not have | Use `git fetch --unshallow` before pushing from a shallow clone |

## 10. Best practices

- **Decide monorepo vs polyrepo based on the team's cross-service change frequency** and CI tooling maturity, not on a blog post.
- **Initialise LFS before the first binary commit.** Retroactively migrating large files from history requires `git filter-repo` and coordination with every clone.
- **Commit `.pre-commit-config.yaml`** so hooks are consistent for everyone. Document `pre-commit install` in CONTRIBUTING.md or automate it with a repository setup script.
- **Use partial clone in CI** (the pipeline only needs the current commit) and sparse checkout in monorepos (the job only needs one service).
- **Keep submodule updates explicit.** Auto-updating submodules on every commit is a CI footgun; update submodule pointers intentionally.

## 11. Knowledge check

1. **(Multiple choice)** A monorepo is preferred over a polyrepo when:
   a) The team wants simpler CI configuration. b) The services have no shared code. *c) Cross-service changes need to be atomic and consistent. d) Access control per service is required.
   - Correct: **c**

2. **(Multiple choice)** After cloning a repository with a submodule, which command initialises and fetches the submodule?
   a) `git submodule fetch` b) `git submodule add` *c) `git submodule update --init --recursive` d) `git pull --recurse-submodules`
   - Correct: **c**

3. **(Multiple choice)** `git clone --filter=blob:none` creates:
   a) A shallow clone with no commit history. b) A clone with no files at all. *c) A partial clone: commit graph and trees downloaded, blobs fetched on demand. d) A sparse clone of one directory.
   - Correct: **c**

4. **(Multiple choice)** Git LFS stores:
   a) Large text files in a compressed format. b) Binaries in a `.git/lfs` directory on the developer's machine. *c) Large files on a separate LFS server; the repository holds pointer files. d) Files that exceed the per-commit size limit.
   - Correct: **c**

5. **(Multiple choice)** The pre-commit framework differs from putting a script in `.git/hooks/pre-commit` because:
   a) It is faster. *b) The configuration is committed to the repository and shared by everyone who clones. c) It supports all Git hook types. d) It does not require Python.
   - Correct: **b**

6. **(Practical)** Write the commands to track `*.psd` files with Git LFS.
   - `git lfs install` (once), then `git lfs track "*.psd"`, then `git add .gitattributes && git commit -m "chore: track PSD files with LFS"`.

7. **(Scenario)** A developer adds a 2 GB video file to a repository and pushes it. Six months later the team realises the repository is 2 GB larger than it should be. What is the correct remediation?
   - Use `git filter-repo --strip-blobs-bigger-than 10M` (or `--path video.mp4 --invert-paths`) to remove the file from all history. All existing clones must be re-cloned or run `git fetch --all` with the rewritten history. The team must also set up Git LFS for future large files. This is disruptive; the lesson: set up LFS before the first binary commit.

8. **(Practical)** Write the `git sparse-checkout` commands to work on only the `services/orders-api` directory of a large cloned repository.
   - `git sparse-checkout init --cone && git sparse-checkout set services/orders-api`

Answers with explanations: [`../exercises/L14_answers.md`](../exercises/L14_answers.md)

## 12. Practical assignment

**Make the Brewbase monorepo lean.** A provided generator creates a fake monorepo with 5,000 commits, large PNG assets in `assets/` and three services.

1. Measure the full clone time and size.
2. Clone again with `--filter=blob:none` and `git sparse-checkout set services/orders-api`. Measure size.
3. In a third copy, move all `*.png` files to Git LFS.
4. Add the shared validation library as a submodule from a provided bare repository.
5. Install pre-commit hooks: ShellCheck, yamllint, trailing-whitespace.
6. Stage a script with trailing whitespace and confirm the hook blocks the commit.

Hints: [`../exercises/L14_hints.md`](../exercises/L14_hints.md) · Solution: [`../exercises/L14_solution.md`](../exercises/L14_solution.md)

## 13. Lesson summary

- **Monorepo** enables atomic cross-service changes; **polyrepo** gives cleaner CI scope and access control. Choose based on cross-service change frequency and tooling maturity.
- **Submodules** pin a dependency to a specific commit in another repository; always initialise them with `--recurse-submodules` and switch to a branch before editing.
- **Shallow clone** (`--depth 1`) and **partial clone** (`--filter=blob:none`) reduce CI clone time; **sparse checkout** further limits the working directory to needed paths.
- **Git LFS** stores large binaries on a separate server; configure it before the first binary commit.
- **The pre-commit framework** commits hook configuration to the repository so quality checks run consistently for everyone.

## 14. Further learning

Optional. This lesson is complete without these.

- [Pro Git chapter 7.11](https://git-scm.com/book/en/v2/Git-Tools-Submodules): complete submodule reference.
- [Git partial clone documentation](https://git-scm.com/docs/partial-clone): official partial clone design document.
- [Git LFS documentation](https://git-lfs.com/): getting started and tracking patterns.
- [pre-commit.com](https://pre-commit.com/): full hook framework documentation and hook catalogue.
- [Monorepo.tools](https://monorepo.tools/): comparison of monorepo tooling (Nx, Turborepo, Bazel, etc.).
