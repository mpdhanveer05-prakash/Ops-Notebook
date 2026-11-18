# LAB08 — One Repository on Three Platforms

**Course:** C09 · **Lab ID:** C09-LAB08 · **Automation:** manual  
**Tier:** saas-free · **Cost:** Free personal accounts; no payment card; repositories deleted at the end  
**Time:** 40–55 minutes

## Scenario

Register an SSH key on GitHub, GitLab.com and Bitbucket Cloud, create a private repository on each, push the `brewbase-ops` repository to all three, and fill in the concept-mapping table from what each platform's UI shows.

## Setup

You need:
- A free personal account on github.com
- A free personal account on gitlab.com
- A free personal account on bitbucket.org
- Your SSH public key (`cat ~/.ssh/id_ed25519.pub`)

## Tasks

1. Register your SSH public key on all three platforms (see section 5.2 of the lesson).
2. Test each registration: `ssh -T git@github.com`, `ssh -T git@gitlab.com`, `ssh -T git@bitbucket.org`.
3. Create a private repository named `brewbase-ops` on each platform (through the web UI or CLI).
4. Add each as a remote: `git remote add github git@github.com:YOU/brewbase-ops.git` (and similar for gitlab, bitbucket).
5. Push `main` to all three: `git push github main`, etc.
6. Verify: `git ls-remote github HEAD`, `git ls-remote gitlab HEAD`, `git ls-remote bitbucket HEAD` — all three should return the same commit SHA.
7. Fill in the concept-mapping table in `exercises/L08_mapping_table.md` from the platform UIs.

## Success criteria

- `git remote -v` shows three remotes.
- `git ls-remote` on each returns the same commit hash.
- The concept-mapping table is complete.

## Cleanup

```bash
# Delete the repositories on each platform (web UI or CLI):
gh repo delete asha/brewbase-ops --yes
glab repo delete asha/brewbase-ops
# Bitbucket: web UI → Repository settings → Delete repository
git remote remove github
git remote remove gitlab
git remote remove bitbucket
```
