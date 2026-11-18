# L08 Practical Assignment — Hints

**Hint 1 (SSH keys):**
Your public key is in `~/.ssh/id_ed25519.pub` (or `id_rsa.pub`). Copy it with `cat ~/.ssh/id_ed25519.pub`. Paste it into each platform's SSH key settings page. Test each with `ssh -T git@github.com`, `ssh -T git@gitlab.com`, `ssh -T git@bitbucket.org`.

**Hint 2 (Adding remotes):**
After creating the repository on each platform, add it as a remote: `git remote add github git@github.com:YOU/brewbase-ops.git`. Push: `git push github main`.

**Hint 3 (ls-remote check):**
`git ls-remote github HEAD` prints the SHA-1 of the HEAD commit on the remote. Compare all three outputs; they should be identical.

**Hint 4 (platforms.md):**
Run `git remote -v` to get the URLs. Create the file, commit it, and push to all three remotes.
