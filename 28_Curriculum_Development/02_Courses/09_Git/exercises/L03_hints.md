# C09-L03 Practical assignment: hints

The assignment is to reverse-engineer a five-commit repository using read-only plumbing commands. Open hints one at a time.

<details><summary>Hint 1: finding the five commits oldest to newest</summary>

`git log --oneline` lists commits newest first. To see them oldest first, add `--reverse`:

```bash
git log --oneline --reverse
```

The third-oldest commit is the one at position 3 (counting from 1). You can get its SHA with:

```bash
git rev-parse HEAD~2
```

`HEAD~2` means: "the grandparent of the current commit, following the first-parent chain".
</details>

<details><summary>Hint 2: finding the blob SHA of README.md in a specific commit</summary>

First get the tree SHA for that commit, then list its entries:

```bash
COMMIT=$(git rev-parse HEAD~2)
TREE=$(git cat-file -p "$COMMIT" | grep '^tree' | awk '{print $2}')
git ls-tree "$TREE" README.md
```

The output format is: `mode SP type SP sha TAB name`. The third field (after the second space) is the blob SHA.

If README.md is in a subdirectory, you may need `git ls-tree -r "$TREE"` to recurse.
</details>

<details><summary>Hint 3: counting unique blob SHAs across all five commits</summary>

Iterate over all five commits and collect the blob SHA for README.md each time, then count unique values:

```bash
for rev in HEAD HEAD~1 HEAD~2 HEAD~3 HEAD~4; do
  TREE=$(git cat-file -p "$(git rev-parse $rev)" | grep '^tree' | awk '{print $2}')
  git ls-tree "$TREE" README.md | awk '{print $3}'
done | sort -u | wc -l
```

If the same blob SHA appears in multiple commits (the file was not changed between those commits), it is counted only once.
</details>

<details><summary>Hint 4: getting the tree SHA at HEAD and counting its entries</summary>

```bash
# Full SHA of the root tree at HEAD
git rev-parse HEAD^{tree}

# Count entries in that tree (each line = one entry)
git ls-tree $(git rev-parse HEAD^{tree}) | wc -l
```

`HEAD^{tree}` is a revision syntax that dereferences the commit to its tree object in one step.
</details>

<details><summary>Hint 5: finding the first commit's SHA from the second commit</summary>

The second commit's parent is the first commit. Inspect the second commit's object:

```bash
git cat-file -p HEAD~3   # the second commit (0-indexed from oldest = HEAD~3)
```

Look for the `parent:` line. That 40-character SHA is the first commit's SHA (Q5).

Alternatively: `git rev-parse HEAD~4` gives you the fifth-oldest ancestor, which from HEAD is the first commit if there are exactly five commits.
</details>
