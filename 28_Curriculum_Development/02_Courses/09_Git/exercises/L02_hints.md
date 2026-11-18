# C09-L02 Practical assignment: hints

Open one hint at a time. The assignment is to write `setup-git.sh NAME EMAIL`.

<details><summary>Hint 1: script skeleton and argument checking</summary>

Start with:

```bash
#!/usr/bin/env bash
set -euo pipefail
if [[ $# -ne 2 ]]; then
  echo "usage: setup-git.sh NAME EMAIL" >&2
  exit 2
fi
name="$1"
email="$2"
```

`$#` is the number of arguments. Quoting `"$1"` and `"$2"` throughout is important — names can contain spaces.
</details>

<details><summary>Hint 2: testing without touching your real ~/.gitconfig</summary>

Git reads its global config from the path in `GIT_CONFIG_GLOBAL` when that variable is set (Git 2.32 and later). While developing and testing your script, run:

```bash
export GIT_CONFIG_GLOBAL=/tmp/test-gitconfig
bash setup-git.sh "Test User" "test@example.com"
cat /tmp/test-gitconfig
unset GIT_CONFIG_GLOBAL
```

This leaves your real `~/.gitconfig` untouched.
</details>

<details><summary>Hint 3: idempotence — why git config is naturally idempotent</summary>

`git config --global key value` replaces the existing value of `key`. It only adds a second entry if you use `--add`. So running your script twice gives the same file. Prove it:

```bash
git config --global --list | sort | uniq -d
```

This prints nothing when there are no duplicate keys.
</details>

<details><summary>Hint 4: propagating .gitattributes to new repositories via templateDir</summary>

Git copies the contents of `init.templateDir` into `.git/` whenever you run `git init`. Set it globally, then create the template file:

```bash
git config --global init.templateDir "$HOME/.config/git/template"
mkdir -p "$HOME/.config/git/template"
cat > "$HOME/.config/git/template/.gitattributes" <<'EOF'
* text=auto
*.sh text eol=lf
EOF
```

After this, `git init myrepo` creates `myrepo/.gitattributes` automatically.
</details>

<details><summary>Hint 5: verifying the .gitattributes takes effect</summary>

In a scratch repository:

```bash
mkdir /tmp/test-repo && cd /tmp/test-repo
git init
printf 'echo hi\r\n' > t.sh   # a CRLF file, as if from Windows
git add t.sh
git ls-files --eol t.sh
```

Expected output: `i/lf  w/crlf  attr/text eol=lf  t.sh`

`i/lf` means the index (what will be committed) has LF. The `.gitattributes` rule worked.
</details>
