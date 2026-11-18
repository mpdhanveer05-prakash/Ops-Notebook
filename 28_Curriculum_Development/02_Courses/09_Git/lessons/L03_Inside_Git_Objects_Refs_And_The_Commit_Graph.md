---
id: C09-L03
title: "Inside Git - objects, refs and the commit graph"
course: C09
module: C09-M1
type: hands-on
level: intermediate
duration: 120
lab_id: C09-LAB03
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Inside Git - objects, refs and the commit graph

## 1. Lesson introduction

When you run `git commit`, something remarkable happens that most developers never examine. Git does not simply save a snapshot of your files and move on. It computes a cryptographic hash of every file, every directory listing, and the commit record itself, then stores each piece as an immutable object addressed by that hash. The result is a content-addressed object store woven together by a directed acyclic graph (DAG) of commits.

This design explains nearly every unusual behaviour you have ever observed in Git. Why can two branches share history without duplicating files? Because both point into the same underlying objects. Why does `git checkout` on an old commit say "detached HEAD"? Because HEAD is simply a pointer file, and when it points directly at a commit instead of a branch name, nothing will update it when you commit again. Why does `git fsck` detect corruption? Because the object ID *is* the content hash — a changed byte produces a different hash and breaks the chain.

Understanding this layer turns Git from a black box into something you can reason about precisely. When you know that a branch is just a file containing a 40-character hash, and that HEAD is just a symbolic reference to that file, you stop worrying about "losing" commits and start reading the graph. Git almost never discards data; it only moves pointers.

This lesson takes you inside the `.git` directory, teaches you to read and write objects directly with plumbing commands, and shows you how to traverse the commit graph confidently.

---

## 2. Prerequisites

Before starting this lesson, you should be comfortable with:

- The three-tree model: working tree, index (staging area), and repository (covered in C09-L02)
- Running `git add`, `git commit`, `git log`, and `git status` without guidance
- Knowing that the `.git` directory exists at the root of every Git repository and is where Git stores its data
- Basic shell navigation (changing directories, running scripts)

No prior knowledge of cryptographic hash functions or low-level storage is required. All concepts are introduced from scratch.

---

## 3. Learning objectives

After this lesson you will be able to:

1. Describe blob, tree, commit, and annotated-tag objects and explain how content addressing uniquely identifies each one
2. Inspect objects and refs directly with `git cat-file`, `git rev-parse`, `git ls-tree`, and by reading files in the `.git` directory
3. Explain branches, HEAD, and detached HEAD as pointers into the commit graph, and navigate the graph using `HEAD~n` and `HEAD^2` syntax
4. Build a commit using plumbing commands (`hash-object`, `update-index`, `write-tree`, `commit-tree`, `update-ref`) and explain which plumbing step each porcelain command (`git add`, `git commit`) performs internally

---

## 4. Conceptual explanation

### 4.1 Content-addressed storage

Every piece of data Git stores is identified by the SHA-1 hash of its content. The key property is that **the same content always produces the same hash**, and two different pieces of content (barring astronomically unlikely SHA-1 collisions) produce different hashes.

This means you never have to manage IDs manually. The identifier for a file called `README.md` containing the text "Hello, Brewbase" is always the same 40-character hex string, regardless of when or where the file was stored. If two branches both contain an identical `README.md`, there is exactly one blob object in the object store, referenced by both commits.

The object store lives in `.git/objects/`. Each object is stored as a zlib-compressed file at a path derived from its hash: the first two hex characters become a directory name, and the remaining 38 characters become the filename. For example, the object with hash `a94a8fe5ccb19ba61c4c0873d391e987982fbbd3` is stored at `.git/objects/a9/4a8fe5ccb19ba61c4c0873d391e987982fbbd3`.

### 4.2 The four object types

Git has exactly four object types. Every piece of data in a repository is one of these.

**Blob** — A blob stores the raw bytes of a single file's content. It contains no filename, no permissions, no timestamp — just the bytes. The filename is stored in the tree object that references the blob.

**Tree** — A tree object represents a directory. It is an ordered list of entries, where each entry has:
- A mode (e.g., `100644` for a regular file, `100755` for an executable, `040000` for a subdirectory)
- A type (`blob` or `tree`)
- A SHA-1 (pointing to the blob or subtree object)
- A name (the filename or directory name)

A tree may reference other trees to represent subdirectories, forming a recursive structure that mirrors the working-tree hierarchy.

**Commit** — A commit object records a snapshot. It contains:
- The SHA-1 of one tree object (the root of the snapshot)
- Zero or more parent SHA-1s (zero for the initial commit, one for a normal commit, two or more for a merge)
- Author (name, email, and Unix timestamp)
- Committer (name, email, and Unix timestamp — may differ from author after rebasing)
- The commit message

**Annotated tag** — An annotated tag is a full object with a target (the SHA-1 of a commit, tree, blob, or another tag), the tagger's identity and timestamp, and a message. It is distinct from a lightweight tag, which is simply a ref file (no object).

### 4.3 The `.git` directory layout

The `.git` directory is Git's entire database. Its key contents:

| Path | Purpose |
|---|---|
| `objects/` | Loose object files, one file per object |
| `objects/pack/` | Packfiles (compressed multi-object bundles) and their indexes |
| `refs/heads/` | One file per local branch, containing the branch-tip commit SHA |
| `refs/tags/` | One file per tag |
| `refs/remotes/` | One file per remote-tracking branch |
| `HEAD` | The current position: either `ref: refs/heads/BRANCH` or a raw SHA (detached) |
| `index` | The staging area, in a binary format |
| `config` | Repository-local configuration (remote URLs, branch tracking, etc.) |
| `COMMIT_EDITMSG` | The message from the last commit, used by editors |
| `ORIG_HEAD` | Saved HEAD before a merge, rebase, or reset |
| `FETCH_HEAD` | Ref written by the most recent fetch |

### 4.4 Refs and symbolic refs

A **ref** is simply a text file containing a 40-character SHA-1 commit ID and a trailing newline. The file `.git/refs/heads/main` might contain:

```
abc1234def5678901234567890abcdef01234567
```

That is the entire implementation of a Git branch: a file with one line.

A **symbolic ref** is a ref that points to another ref by name rather than directly to a commit. The `HEAD` file is the most important symbolic ref. When you are on the `main` branch it contains:

```
ref: refs/heads/main
```

When you commit, Git:
1. Reads HEAD to find the current branch path (`refs/heads/main`)
2. Writes the new commit object to the object store
3. Overwrites `.git/refs/heads/main` with the new commit's SHA-1

That is the complete mechanism for a branch advancing on commit. No more complexity is involved.

### 4.5 The commit graph as a DAG

Git's history is a **directed acyclic graph** (DAG) of commit objects. Each commit carries a list of parent SHA-1s, creating directed edges backward in time.

- A root commit has zero parents.
- A regular commit has one parent.
- A merge commit has two or more parents.

Because the graph is **acyclic**, you can never create a cycle: a commit's ID depends on its parents' IDs, so a commit cannot be an ancestor of itself.

**Navigating the graph:**

| Syntax | Meaning |
|---|---|
| `HEAD~1` or `HEAD~` | First parent of HEAD |
| `HEAD~2` | First parent's first parent of HEAD |
| `HEAD^1` | First parent of HEAD (same as `HEAD~`) |
| `HEAD^2` | Second parent of HEAD (the merged-in branch, only valid on a merge commit) |
| `main@{1}` | Where `main` pointed one reflog entry ago |
| `HEAD@{3}` | Where HEAD pointed three entries ago (reflog) |

The `~` operator always follows the first-parent chain; `^N` selects the Nth parent at a single commit. For a linear history these are equivalent, but they diverge at merge commits.

### 4.6 Detached HEAD

**Detached HEAD** is the state where the `HEAD` file contains a raw commit SHA-1 instead of `ref: refs/heads/BRANCH`. This happens when you check out:

- A commit directly: `git switch --detach abc1234`
- A tag: `git checkout v1.0`
- A remote-tracking ref: `git checkout origin/main`

In detached HEAD state, any new commits you create are recorded in the object store, and HEAD advances to track them, but no branch advances. If you later switch to a different branch without first creating a named branch, those commits become unreachable from any ref. Git's garbage collector (`git gc`) will eventually delete unreachable objects.

**Escaping detached HEAD:**

```bash
# If you made commits you want to keep
git switch -c new-branch-name

# If you just explored and made no commits worth keeping
git switch main
```

### 4.7 Plumbing vs porcelain

Git commands are divided into **porcelain** (high-level, user-friendly) and **plumbing** (low-level, scriptable) commands.

| Porcelain command | Equivalent plumbing steps |
|---|---|
| `git add file` | `git hash-object -w file` → `git update-index --add --cacheinfo MODE,SHA,name` |
| `git commit -m "msg"` | `git write-tree` → `git commit-tree TREE -p PARENT -m "msg"` → `git update-ref refs/heads/BRANCH COMMIT` |
| `git tag -a NAME -m "msg"` | `git mktag` with tag object content |
| `git log` | `git rev-list` + `git cat-file` |

Understanding plumbing commands is not required for daily work, but they are invaluable for scripting, debugging, and deeply understanding what went wrong in a complex merge or rebase.

### Key terms

| Term | Definition |
|---|---|
| **blob** | A Git object storing the raw bytes of a file's content, with no metadata |
| **tree** | A Git object listing directory entries (blobs and subtrees) with their names and modes |
| **commit object** | A Git object recording a tree snapshot, parent(s), author/committer, and message |
| **annotated tag object** | A Git object wrapping another object with tagger identity, timestamp, and message |
| **object ID (SHA-1)** | The 40-hex-character identifier computed by hashing an object's type header and content |
| **content-addressed storage** | A storage system where the address of data is derived from the data itself |
| **loose object** | An object stored as an individual compressed file in `.git/objects/AB/CDEF...` |
| **packfile** | A compressed bundle of multiple objects, stored in `.git/objects/pack/` |
| **ref** | A named pointer to a commit, stored as a file containing a 40-char SHA-1 |
| **symbolic ref** | A ref whose value is the name of another ref (e.g., `HEAD` → `ref: refs/heads/main`) |
| **HEAD** | The symbolic ref (or bare commit SHA in detached state) indicating the current position |
| **detached HEAD** | State where HEAD contains a commit SHA directly, not a branch name |
| **DAG** | Directed Acyclic Graph — the mathematical structure of Git's commit history |
| **plumbing vs porcelain** | Git's own distinction between low-level scriptable commands and high-level user commands |
| **commit graph** | The full DAG of commit objects and their parent relationships in a repository |

---

## 5. Architecture and working principles

### Object model: commit, tree, blob

```mermaid
%% C09-D03 Git objects - commit, tree and blob
classDiagram
    class CommitObject {
        +tree: SHA-1
        +parent: SHA-1 (0..n)
        +author: name email timestamp
        +committer: name email timestamp
        +message: text
    }
    class TreeObject {
        +mode: 100644|100755|040000
        +type: blob|tree
        +sha1: object ID
        +name: filename
    }
    class BlobObject {
        +content: file bytes
    }
    CommitObject "1" --> "1" TreeObject : tree
    TreeObject "1" --> "*" BlobObject : blob entries
    TreeObject "1" --> "*" TreeObject : subtree entries
```

**Caption:** C09-D03 — The four Git object types and their relationships. A commit points to exactly one root tree; that tree lists blob (file) and tree (subdirectory) entries; blobs hold raw file bytes.

**Alt text:** A class diagram showing three Git object types. CommitObject contains fields for tree SHA-1, zero-or-more parent SHA-1 values, author identity and timestamp, committer identity and timestamp, and a message string. TreeObject contains a list of entries each with a mode (100644 for a regular file, 100755 for an executable, or 040000 for a subdirectory), a type (blob or tree), a SHA-1, and a name. BlobObject contains only raw content bytes. CommitObject points to one TreeObject via a "tree" arrow. TreeObject points to zero or more BlobObjects via "blob entries" arrows and to zero or more TreeObjects via "subtree entries" arrows, expressing recursive directory nesting.

### Branches and HEAD as pointers

```mermaid
%% C09-D04 Branches and HEAD as pointers into the commit graph
flowchart LR
    HEAD["HEAD<br/>(symbolic ref:<br/>ref: refs/heads/main)"]
    main["refs/heads/main<br/>= abc1234 (branch pointer)"]
    feature["refs/heads/feature/x<br/>= def5678"]
    C3["commit abc1234<br/>parent: ghi9012"]
    C2["commit ghi9012<br/>parent: jkl3456"]
    C1["commit jkl3456<br/>(root commit)"]
    CF["commit def5678<br/>parent: ghi9012"]
    HEAD --> main
    main --> C3
    feature --> CF
    C3 -->|parent| C2
    CF -->|parent| C2
    C2 -->|parent| C1
```

**Caption:** C09-D04 — HEAD is a symbolic ref pointing to the branch ref file for `main`. Both `main` and `feature/x` are files whose contents are commit SHAs. The commits form a DAG: `main` and `feature/x` share `ghi9012` as a common ancestor.

**Alt text:** A flowchart with HEAD on the left pointing to refs/heads/main, which points to commit abc1234. A separate branch refs/heads/feature/x points to commit def5678. Commit abc1234 has a parent arrow to commit ghi9012. Commit def5678 also has a parent arrow to ghi9012, showing that both branches diverged from the same ancestor. Commit ghi9012 has a parent arrow to jkl3456, the root commit.

**Step-by-step flow:**

1. `HEAD` is a symbolic ref. Its file at `.git/HEAD` reads `ref: refs/heads/main`.
2. Git resolves that to `.git/refs/heads/main`, which contains the 40-char SHA of the branch tip.
3. The commit at that SHA contains a `tree` field pointing to the root tree object for that snapshot.
4. The root tree lists entries: each entry is a `(mode, type, sha, name)` tuple pointing to a blob or subtree.
5. Blobs are leaf nodes: they contain only file bytes, no further pointers.
6. When you run `git commit`, Git writes new blob(s), a new tree, and a new commit object, then rewrites the branch ref file — a single atomic file write.
7. `feature/x` shares commit `ghi9012` with `main` because both simply store that commit's SHA as a parent. No data is duplicated.
8. In detached HEAD, step 1 changes: `.git/HEAD` contains a raw SHA instead of `ref: refs/heads/BRANCH`, so step 6 updates HEAD directly but advances no branch.

---

## 6. Real-world engineering examples

### 6.1 Why Git "never loses data" — until it does

A DevOps engineer at a small agency accidentally runs `git reset --hard HEAD~5` to "undo the last five messy commits". The commits are gone from `git log`, but are they gone from Git? No — the objects are still in `.git/objects/` because they are still referenced in `.git/logs/HEAD` (the reflog). The engineer runs `git reflog` and immediately sees `HEAD@{1}` pointing to the commit that was HEAD before the reset. Because she understands that a branch is just a file containing a SHA, she runs `git branch rescue HEAD@{1}` and the work is back.

The lesson: Git does not delete committed objects immediately. They remain as *loose objects* until `git gc` prunes unreachable objects after the reflog expiry period (90 days by default). What looks like "lost" data is usually a ref pointing to a different commit.

### 6.2 Content addressing as natural deduplication

The Brewbase repository has had a 2 KB `README.md` for 400 commits. That file has been edited 12 times. How much disk space does Git use for `README.md` across all 400 commits?

- 388 commits reference the same blob object (the last-edited version at that time).
- 12 edits produce 12 unique blob objects.
- Total: 13 blob objects (the original plus 12 edits), not 400 copies.

The same mechanism means that renaming a directory does not duplicate any blobs — the new tree object lists the same blob SHAs under new names.

### 6.3 Detecting corruption with git fsck

A storage array silently flips a bit in an object file during a backup. When the operations team runs `git fsck` on the bare repository, it reports: `error: sha1 mismatch for objects/ab/cd1234...`. The hash of the file's content no longer matches its filename. The team restores from a known-good backup and verifies with `git fsck` again before continuing.

This detection is free: it requires no external checksum database because the filename *is* the checksum.

## 7. Technical demonstration

Run these commands on `ubu1` (or in Git Bash). The SHA values you see will differ from the examples because they depend on the exact content, author and timestamp.

### 7.1 Inspect an existing repository

```bash
cd ~/brewbase-ops          # your repository from C09-LAB02
git log --oneline -3       # pick any commit short ID, e.g. 7229d7f
git cat-file -t 7229d7f    # → commit
git cat-file -p 7229d7f    # shows tree SHA, author, message
```

```text
commit
tree 4b825dc642cb6eb9a060e54bf8d69288fbee4904
author Asha Rao <asha@example.com> 1731388798 +0530
committer Asha Rao <asha@example.com> 1731388798 +0530

chore: import brewbase-ops scripts and config
```

The tree SHA is unique to the content of the snapshot. Inspect the tree:

```bash
TREE=$(git cat-file -p HEAD | grep '^tree' | awk '{print $2}')
git ls-tree $TREE
```

```text
100644 blob a4ca2d1f...  .gitattributes
100644 blob e69de29b...  README.md
100755 blob 450199ba...  bin/check-orders
100644 blob e73c54b9...  config/app.conf
```

Each entry is `(mode, type, sha, name)`. Inspect one blob:

```bash
git cat-file -p 450199ba   # the check-orders script content
```

### 7.2 Navigate the graph with rev-parse

```bash
git rev-parse HEAD          # full 40-char SHA of current commit
git rev-parse HEAD~1        # parent commit
git rev-parse HEAD^{tree}   # the tree object at HEAD
cat .git/HEAD               # → ref: refs/heads/main
cat .git/refs/heads/main    # → the 40-char SHA
```

### 7.3 Build a commit entirely with plumbing

In a fresh empty repository, build two commits without using `git add` or `git commit`:

```bash
mkdir ~/git-plumbing && cd ~/git-plumbing && git init

# Step 1: create a blob
BLOB=$(printf 'orders: healthy\n' | git hash-object --stdin -w)
echo "Blob: $BLOB"

# Step 2: build a tree with that blob
git update-index --add --cacheinfo 100644,"$BLOB",status.txt
TREE1=$(git write-tree)
echo "Tree: $TREE1"

# Step 3: create the first commit (no parent)
C1=$(echo "chore: initial status" | git commit-tree "$TREE1")
echo "Commit 1: $C1"

# Step 4: a second commit with a changed blob
BLOB2=$(printf 'orders: healthy\nworker: running\n' | git hash-object --stdin -w)
git update-index --add --cacheinfo 100644,"$BLOB2",status.txt
TREE2=$(git write-tree)
C2=$(echo "feat: add worker status" | git commit-tree "$TREE2" -p "$C1")
echo "Commit 2: $C2"

# Step 5: point main at the second commit
git update-ref refs/heads/main "$C2"

# Step 6: verify
git log --oneline
git show --stat HEAD
```

```text
a3f21bc feat: add worker status
7e01d9a chore: initial status
commit a3f21bc...
 status.txt | 1 +
 1 file changed, 1 insertion(+)
```

These are real commits indistinguishable from commits made with porcelain commands.

### 7.4 Detached HEAD and safe escape

```bash
git switch --detach HEAD~1    # detach at the parent
cat .git/HEAD                  # → a raw SHA, not "ref: ..."
echo "extra line" >> status.txt
git add status.txt && git commit -m "test: a detached commit"
# This creates a commit but no branch advances.

git switch -c recovery         # name the tip commit — it cannot expire now
git log --oneline recovery
```

The commit is now reachable from `recovery` and will not be pruned by `git gc`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB03_Make_A_Commit_By_Hand/README.md`](../labs/LAB03_Make_A_Commit_By_Hand/README.md).

- **Objective:** in a fresh repository, create two blob objects, a tree and two commits with plumbing commands only (`hash-object`, `update-index`, `write-tree`, `commit-tree`, `update-ref`), then confirm `git log` and `git show` display them as normal commits. Explore detached HEAD and recover the work onto a named branch.
- **Environment and cost:** local (`ubu1` or Git Bash on host); free; 30-45 minutes.
- **You will:** manually trace every step that `git add` and `git commit` perform internally; use `git cat-file` and `git ls-tree` to verify each object; create a detached-HEAD commit and use `git switch -c` to rescue it.
- **Validation:** `bash check.sh` verifies the graph shape, the plumbing commits are reachable from `main`, and the commit objects have correct parents.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `git cat-file` returns `fatal: Not a valid object name` | SHA typo, or the object is in a packfile not yet unpacked | Use the first 7+ characters; `git cat-file -t $(git rev-parse HEAD)` to test |
| Wrote a plumbing commit but `git log` is empty | Forgot `git update-ref` or used wrong ref path | Run `git update-ref refs/heads/main <commit-sha>`; check with `cat .git/refs/heads/main` |
| Detached HEAD after `git checkout COMMIT` | Normal state: HEAD contains a bare SHA | Run `git switch -c <name>` to attach it to a branch |
| `HEAD~2` gives unexpected commit | `~` follows first-parent chain; at a merge commit it goes along main, not the merged branch | Use `HEAD^2` for the second parent of a merge |
| `git hash-object` produces a different SHA on Windows | Line endings in the content differ (CRLF vs LF) | Use `printf '...\n'` instead of `echo` and pipe with `--stdin`; `echo` on Windows adds `\r\n` |
| `git rev-parse HEAD^{tree}` fails | No commits yet in the repository | Make at least one commit first |

## 10. Best practices

- **Use `git cat-file -p` and `git ls-tree HEAD` to understand an unexpected merge or rebase result.** When two branches "share the same file content" but show a conflict, inspecting the blob SHAs makes the actual difference visible.
- **Keep objects small.** A 50 MB binary added to history is stored as a 50 MB blob for every commit that references it. Consider Git LFS (C09-L14) for large assets; once a large blob is committed, it remains in the repository's object store even after deletion.
- **Understand the DAG before any reset, rebase or force-push.** Draw (or use `git log --graph`) the graph before and after so you know which commits will become unreachable.
- **Never edit files in `.git/objects/` directly.** The filename is the content hash; a manual edit breaks the hash chain and corrupts the repository. All repairs go through Git commands.
- **Use `git rev-parse` to get full SHAs for scripts.** Short SHAs can be ambiguous in a large repository; `$(git rev-parse HEAD)` is always unambiguous.

## 11. Knowledge check

Answer the questions below before looking at the answer key in `../exercises/L03_answers.md`.

1. What type of Git object stores the raw bytes of a single file's content?
   a) commit
   b) tree
   c) blob
   d) tag
   *c

2. Two files in a repository have identical content. How many blob objects does Git store for them?
   a) Two — one per file
   b) One — both tree entries reference the same SHA
   c) Zero — Git optimises duplicate content by not creating blobs
   d) Two — but they are compressed into a single packfile entry
   *b

3. `HEAD~2` refers to:
   a) The second branch HEAD points to
   b) Two commits after the current HEAD
   c) The grandparent of HEAD, following the first parent at each merge
   d) The second parent of a merge commit at HEAD
   *c

4. After `git switch --detach abc1234`, what does `.git/HEAD` contain?
   a) `ref: refs/heads/abc1234`
   b) The short 7-character ID `abc1234`
   c) The full 40-character SHA-1 of commit `abc1234`
   d) Nothing — HEAD is empty in detached state
   *c

5. The plumbing command that creates a tree object from the current index is:
   a) `git update-index`
   b) `git hash-object`
   c) `git write-tree`
   d) `git update-ref`
   *c

6. A `refs/heads/main` file contains:
   a) A list of all commits reachable from main
   b) The SHA-1 of the commit at the tip of main
   c) The name of the currently checked-out branch
   d) A diff of all uncommitted changes on main
   *b

7. What is a packfile?
   a) A compressed bundle of multiple Git objects, created by `git gc` or during `git fetch`
   b) A ZIP archive of your project files
   c) The binary format Git uses to store the index
   d) The file sent over the network when you run `git push`
   *a

8. A merge commit differs from a regular commit because it:
   a) Has no tree object
   b) Points to the same tree as its first parent
   c) Has two or more parent commit SHAs
   d) Has a special `merge: true` flag in its header
   *c

## 12. Practical assignment

### Reverse-engineer a commit graph

A provided init script creates a small repository with five commits and several files. Using only **read-only** plumbing and porcelain commands (`git log`, `git cat-file`, `git ls-tree`, `git rev-parse`) — not `git checkout` or `git restore` — answer the following questions and record them in a file called `answers.txt`.

**Setup:**

```bash
cd ~/c09-labs/LAB03_Make_A_Commit_By_Hand
bash setup.sh           # creates ~/c09-work/lab03/five-commits/
cd ~/c09-work/lab03/five-commits
```

**Questions:**

```text
Q1=<blob SHA-1 of README.md in the third-oldest commit (HEAD~2)>
Q2=<number of unique blob SHAs for README.md across all five commits>
Q3=<full SHA-1 of the tree at HEAD>
Q4=<number of entries in the root tree at HEAD>
Q5=<SHA-1 of the second commit's parent (the first commit)>
```

**Useful commands:**

```bash
git log --oneline                      # list commits oldest to newest
git rev-parse HEAD~2                   # SHA of the third-oldest commit
git cat-file -p <commit-sha>           # inspect a commit
git ls-tree <tree-sha>                 # list tree entries
git cat-file -p <tree-sha>             # same, different output style
```

**Deliverable:** `~/c09-work/lab03/answers.txt` with the five `Q=value` lines.

**Hints:** `../exercises/L03_hints.md`.

**Reference solution:** `../exercises/L03_solution.md`.

## 13. Lesson summary

Git's object store is the foundation that makes everything else in this course predictable.

- **Four object types:** blob (file bytes), tree (directory listing), commit (snapshot + parents + message), annotated tag (tag object wrapping a commit).
- **Content addressing:** an object's SHA-1 is computed from its content. Same content = same SHA = one copy stored. Corruption is detected automatically.
- **`.git` layout:** `objects/` holds loose objects and packfiles; `refs/heads/` and `refs/tags/` hold branch and tag pointers; `HEAD` is a symbolic ref to the current branch.
- **Branches are files:** `refs/heads/main` is a text file containing one SHA-1. Creating or deleting a branch is a file write.
- **HEAD:** a symbolic ref; in detached state it holds a raw SHA. Any commit made in detached state belongs to no branch and will be garbage-collected unless you name it with `git switch -c`.
- **Graph navigation:** `HEAD~2` follows the first parent twice; `HEAD^2` selects the second parent of a merge commit.
- **Plumbing vs porcelain:** `git add` = `hash-object` + `update-index`; `git commit` = `write-tree` + `commit-tree` + `update-ref`. Every porcelain command is a sequence of these.

Understanding this layer turns debugging from guesswork into graph reading.

## 14. Further learning

| Resource | Focus |
|---|---|
| *Pro Git* ch. 10 "Git Internals" (free at [git-scm.com/book](https://git-scm.com/book/en/v2/Git-Internals-Plumbing-and-Porcelain)) | The authoritative deep dive: object formats, packfiles, the transfer protocol, and the refspec system |
| `git-internals` PDF by Scott Chacon (Peepcode, now free) | A dense but clear walkthrough of every file in `.git/`, written before it became ch. 10 of Pro Git |
| `git cat-file` and `git ls-tree` manpages (`git help cat-file`) | Exact flag reference for the plumbing inspection commands used in this lesson |
| C09-L11 (Undoing mistakes) | Shows how knowing the object store and reflog prevents "lost" commits from staying lost |
