# C09-L03 Practical assignment: reference solution

## Setup recap

```bash
cd ~/c09-labs/LAB03_Make_A_Commit_By_Hand
bash setup.sh
cd ~/c09-work/lab03/five-commits
```

The `setup.sh` script creates five commits that add or modify `README.md`, `app.py`, and `config/settings.yaml`. The file `README.md` is modified in commits 1, 3, and 5 (three unique blobs); `app.py` is modified in commits 2 and 4 (two unique blobs).

## Reference commands

```bash
# Q1: blob SHA of README.md in the third-oldest commit (HEAD~2)
THIRD=$(git rev-parse HEAD~2)
TREE3=$(git cat-file -p "$THIRD" | grep '^tree' | awk '{print $2}')
Q1=$(git ls-tree "$TREE3" README.md | awk '{print $3}')
echo "Q1=$Q1"

# Q2: number of unique blob SHAs for README.md across all five commits
Q2=$(for rev in HEAD HEAD~1 HEAD~2 HEAD~3 HEAD~4; do
  T=$(git cat-file -p "$(git rev-parse $rev)" | grep '^tree' | awk '{print $2}')
  git ls-tree "$T" README.md | awk '{print $3}'
done | sort -u | wc -l | tr -d ' ')
echo "Q2=$Q2"

# Q3: full SHA-1 of the tree at HEAD
Q3=$(git rev-parse HEAD^{tree})
echo "Q3=$Q3"

# Q4: number of entries in the root tree at HEAD
Q4=$(git ls-tree "$Q3" | wc -l | tr -d ' ')
echo "Q4=$Q4"

# Q5: SHA-1 of the second commit's parent (the first commit)
SECOND=$(git rev-parse HEAD~3)
Q5=$(git cat-file -p "$SECOND" | grep '^parent' | awk '{print $2}')
echo "Q5=$Q5"

# Write answers
cat > ~/c09-work/lab03/answers.txt <<EOF
Q1=$Q1
Q2=$Q2
Q3=$Q3
Q4=$Q4
Q5=$Q5
EOF
cat ~/c09-work/lab03/answers.txt
```

## Expected output

```text
Q1=<40-char sha — changes with timestamps, but should match README.md content from commit 3>
Q2=3
Q3=<40-char sha>
Q4=3
Q5=<40-char sha matching commit 1>
```

- **Q2 = 3** because README.md is changed in commits 1, 3, and 5 — three distinct content versions = three unique blob SHAs.
- **Q4 = 3** because the root tree at HEAD has three entries: `README.md`, `app.py`, and `config/` (a subtree).

## Validation

The `check.sh` script reads `~/c09-work/lab03/answers.txt` and verifies:
- `Q1` matches `git ls-tree HEAD~2 README.md`'s blob SHA
- `Q2` equals `3`
- `Q3` matches `git rev-parse HEAD^{tree}`
- `Q4` equals `3`
- `Q5` matches `git rev-parse HEAD~4`

## Key takeaways

Knowing that every file version is stored as a blob with a content-derived SHA means:
- Two commits sharing an unchanged file share the same blob SHA — no data duplication.
- Detecting whether a file changed between two commits is a single SHA comparison, not a byte-by-byte diff.
- These properties are what make `git diff --stat` and `git log -- path` fast regardless of repository age.
