# L12 Practical Assignment — Reference Solution

```bash
# Web front end simulation (GitHub flow)
mkdir -p ~/brewbase-web && cd ~/brewbase-web && git init -b main
echo "# front end" > README.md && git add . && git commit -m "initial"

git switch -c feature/login-redesign
echo "login: v2" >> ui.txt && git add . && git commit -m "feat(ui): redesign login"
git switch main && git merge --no-ff feature/login-redesign -m "Merge feature/login-redesign"
git branch -d feature/login-redesign

git switch -c feature/dark-mode
echo "theme: dark" >> ui.txt && git add . && git commit -m "feat(ui): add dark mode"
git switch main && git merge --no-ff feature/dark-mode -m "Merge feature/dark-mode"
git branch -d feature/dark-mode

git switch -c hotfix/button-css
echo "button: fixed" >> ui.txt && git add . && git commit -m "fix(ui): fix button padding"
git switch main && git merge --no-ff hotfix/button-css -m "Merge hotfix/button-css"
git tag -a v0.2.1 -m "Hotfix v0.2.1"
git branch -d hotfix/button-css

git log --oneline --graph --all > /tmp/github-flow-log.txt
cat /tmp/github-flow-log.txt
```

For `docs/branching-strategy.md` content, see section 12 of the lesson.
