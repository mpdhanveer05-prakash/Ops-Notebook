# C09-L04 Practical assignment: reference solution

## Setup

```bash
bash ~/c09-labs/LAB04_Two_Features_Two_Kinds_Of_Merge/setup.sh
cd ~/c09-work/lab04/brewbase-week
```

## Task 1 — fast-forward merge

```bash
git switch -c feature/timestamp-logging
sed -i 's/echo .worker starting./echo "$(date): worker started"/' worker.sh
git add worker.sh
git commit -m "feat: add timestamp logging to worker"
git switch main
git merge feature/timestamp-logging
# Output: "Fast-forward"
```

## Task 2 — --no-ff merge (with or without conflict)

```bash
# On main: add LOG_LEVEL
echo "LOG_LEVEL=info" >> config/app.conf
git add config/app.conf
git commit -m "config: set log level"

# On feature branch: add MAX_RETRIES
git switch -c feature/retry-logic
echo "MAX_RETRIES=3" >> config/app.conf
git add config/app.conf
git commit -m "feat: add retry limit to config"

# Back to main and merge --no-ff
git switch main
git merge --no-ff feature/retry-logic -m "merge: add retry logic"
# If conflict: edit config/app.conf to keep both LOG_LEVEL and MAX_RETRIES,
# then: git add config/app.conf && git merge --continue
```

## Task 3 — three-way merge with conflict

```bash
# On main: change timeout to 60
sed -i 's/timeout=10/timeout=60/' config/app.conf
git add config/app.conf
git commit -m "config: raise timeout to 60s"

# On feature branch: change timeout to 30
git switch -c feature/health-endpoint
sed -i 's/timeout=10/timeout=30/' config/app.conf
git add config/app.conf
git commit -m "feat: lower timeout for health checks"

# Back to main and merge (conflict expected)
git switch main
git merge feature/health-endpoint
# Conflict in config/app.conf: edit to timeout=45
sed -i '/<<<<<<</,/>>>>>>>/c\timeout=45' config/app.conf
# Or manually: open the file, replace the conflict block with: timeout=45
git add config/app.conf
git commit   # accept default merge commit message
```

## Cleanup

```bash
git branch --merged main
git branch -d feature/timestamp-logging feature/retry-logic feature/health-endpoint
```

## Expected graph output

```text
*   e7a1b2c (HEAD -> main) Merge branch 'feature/health-endpoint'
|\
| * d6e5f4a (feature/health-endpoint) feat: lower timeout for health checks
* | c3b2a1d config: raise timeout to 60s
|/
*   b1a0987 merge: add retry logic
|\
| * a9876b5 (feature/retry-logic) feat: add retry limit to config
* | 9876543 config: set log level
|/
* 8765432 (feature/timestamp-logging) feat: add timestamp logging to worker
* 7654321 Add worker startup script
* 6543210 Initial: base configuration
```

Annotations:
- `feature/timestamp-logging`: **fast-forward** — no merge commit, main pointer simply advanced
- `merge: add retry logic`: **--no-ff** — merge commit forced even if straight-line
- `Merge branch 'feature/health-endpoint'`: **three-way merge with conflict** — both branches modified the same line

## Validation

```bash
bash ~/c09-labs/LAB04_Two_Features_Two_Kinds_Of_Merge/check.sh
```
