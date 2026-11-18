# C09-L01 Knowledge check: answers

1. **b) A snapshot of every tracked file, with author, time, message and parent.** Git computes diffs between snapshots when you ask; it does not store a commit as a list of changed lines (a). In Git, commits are created locally (c), and Git does not record owners or permissions other than the executable bit (d).

2. **b) `input`.** The most specific level wins: local (`.git/config`) overrides global, which overrides system. `git config --show-origin core.autocrlf` would show `file:.git/config  input`. Git never reports a "conflict" between levels.

3. Examples. **Individual:** an unlimited undo and a record of why each change was made, so you can experiment safely. **Team:** several people can change the same files in parallel and combine the work, with a record of who changed what. **Operations:** an audit trail of every change to production configuration and exact rollback to a known good state (and the ability to rebuild a system from what is recorded).

4. Any two: centralised systems such as Perforce support **exclusive file locking**, which matters because binary assets (textures, models, video) cannot be merged, so two artists must not edit one at the same time; clients do **not need the full history** of multi-gigabyte files, only the versions they work on, while a Git clone would download every version of every asset; the **server controls fine-grained permissions** per directory. Distributed Git's strengths (offline commits, cheap branches) matter less for that content.

5. The script was committed with **CRLF line endings**, so the first line is really `#!/usr/bin/env bash\r` and the system looks for a program called `bash\r`. Git Bash on Windows tolerates the carriage returns, which is why it worked on the laptop. Permanent fix: commit a `.gitattributes` with `*.sh text eol=lf` (and usually `* text=auto`), run `git add --renormalize .`, and commit. The rule travels with the repository, so it protects everyone regardless of their `core.autocrlf`.

6. On ubu1:
   ```bash
   git config --global user.name "Ravi Kumar"
   git config --global user.email "ravi@example.com"
   git config --global init.defaultBranch main
   git config --global core.editor nano
   git config --global core.autocrlf input
   git config --list --show-origin --show-scope
   ```
   Every value shows `global  file:/home/<user>/.gitconfig`. (`git config --global --list --show-origin` is also acceptable.)

7. `i/crlf`: the version in the **index** (what will be committed, or is committed) has CRLF line endings. `w/crlf`: the file in the **working folder** has CRLF. `attr/` empty: **no `.gitattributes` rule** applies. For a `.sh` file this is wrong: the repository will deliver CRLF to every Linux clone and the script will fail there. Add `*.sh text eol=lf`, renormalise and commit; afterwards it shows `i/lf ... attr/text eol=lf`.

8. `git update-index --chmod=+x deploy.sh` (for a tracked file) or `git add --chmod=+x deploy.sh` (when adding it), then commit; `git ls-files -s deploy.sh` should show `100755`. `chmod +x` does not help on Windows because Windows filesystems have no execute bit and Git sets `core.fileMode=false` there, so it ignores the working folder's mode; you must change Git's record directly.

9. `.gitattributes` is **committed in the repository**, so it applies automatically to every clone, every machine and every new team member, and it **overrides** each person's `core.autocrlf`. A personal setting depends on everyone configuring every machine correctly and never changing it; one misconfigured machine is enough to commit CRLF files.
