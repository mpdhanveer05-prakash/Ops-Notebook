# L07 Practical Assignment — Hints

**Hint 1 (Bare repo permissions):**
Create a `git` group: `sudo groupadd git`. Add users: `sudo usermod -aG git asha`. Set the directory: `sudo chown -R :git /srv/git/brewbase-ops.git && sudo chmod -R g+rw /srv/git/brewbase-ops.git`.

**Hint 2 (Two clones):**
`git clone ssh://asha@ubu1/srv/git/brewbase-ops.git ~/asha-clone` and similarly for ravi. Work in each directory separately.

**Hint 3 (Rejected push):**
In Ravi's clone: `git fetch origin && git rebase origin/main && git push origin main`.

**Hint 4 (workflow doc):**
The file goes in `docs/remote-workflow.md` and needs a commit: `git add docs/remote-workflow.md && git commit -m "docs: add remote workflow guide"`.
