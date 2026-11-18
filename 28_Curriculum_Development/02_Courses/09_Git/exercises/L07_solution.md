# L07 Practical Assignment — Reference Solution

```bash
# 1. Set up bare repo on ubu1
ssh ubu1
sudo groupadd git 2>/dev/null || true
sudo usermod -aG git "$USER"
sudo mkdir -p /srv/git
sudo git init --bare /srv/git/brewbase-ops.git
sudo chown -R :git /srv/git/brewbase-ops.git
sudo chmod -R g+rw /srv/git/brewbase-ops.git
exit

# 2. Two clones on host
git clone ssh://"$USER"@ubu1/srv/git/brewbase-ops.git ~/asha-clone
git clone ssh://"$USER"@ubu1/srv/git/brewbase-ops.git ~/ravi-clone

# 3. Asha commits and pushes (clone 1)
cd ~/asha-clone
echo "# Brewbase ops" > README.md
git add README.md && git commit -m "docs: initial README"
git push -u origin main
echo "log_level: info" >> config.yml
git add . && git commit -m "feat: add log level"
git push

# 4. Ravi commits, push rejected, fix (clone 2)
cd ~/ravi-clone
echo "port: 5432" > config.yml
git add . && git commit -m "feat: add db port config"
echo "timeout: 30" >> config.yml
git add . && git commit -m "feat: add timeout config"
git push origin main  # rejected
git fetch origin
git rebase origin/main
git push origin main  # succeeds

# 5. Workflow doc
mkdir -p docs
cat > docs/remote-workflow.md <<'EOF'
# Remote Workflow

The team uses a bare repository on ubu1 as the shared remote (origin).
Before starting work, run `git fetch origin` to update remote-tracking
branches. After committing, run `git rebase origin/main` to integrate
any new commits from teammates, then `git push origin main`. Never
force-push main; integrate first.
EOF
git add docs/remote-workflow.md && git commit -m "docs: add remote workflow guide"
git push
```
