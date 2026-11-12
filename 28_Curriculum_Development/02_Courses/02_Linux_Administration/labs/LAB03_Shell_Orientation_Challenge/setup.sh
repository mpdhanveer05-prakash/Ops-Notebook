#!/usr/bin/env bash
# C02-LAB03 setup (ubu1, as learner; no sudo needed).
# Creates ~/c02-lab03 (or $C02_LAB03_DIR) with answers.txt (15 questions) and the file that garbles the terminal.
# Re-running keeps an existing answers.txt and rewrites the garbled file with a new hidden word.
set -euo pipefail
LAB="${C02_LAB03_DIR:-$HOME/c02-lab03}"

if [[ -e "$LAB" && ! -e "$LAB/.c02-lab03" ]]; then
  echo "FAIL $LAB exists but was not created by this lab; move it away first." >&2
  exit 1
fi
mkdir -p "$LAB"
touch "$LAB/.c02-lab03"

words=(crema cortado ristretto macchiato affogato doppio lungo)
word=${words[RANDOM % ${#words[@]}]}
# ESC ( 0 switches the terminal to the DEC line-drawing character set: lower-case letters turn into
# symbols. The hidden word is lower case, so 'cat' shows it scrambled; 'cat -v' or 'less' shows it plainly.
printf 'Brewbase barista notes\n\033(0the hidden word is: %s\nnothing after this line looks normal until you type: reset\n' "$word" > "$LAB/do-not-cat-me.txt"

[[ -e "$LAB/answers.txt" ]] || cat > "$LAB/answers.txt" <<'TXT'
# C02-LAB03 answers. Replace each ? with your answer. One key=value per line, no spaces around =.
# 1  The full path of YOUR login shell (as recorded for your account)
login_shell=?
# 2  How many shell paths (lines starting with /) are listed in /etc/shells
shells_count=?
# 3  Is cd a builtin or a file? (one word)
cd_type=?
# 4  Is echo a builtin, a file, or both? (one word)
echo_type=?
# 5  The full path of the program that runs when you type passwd
passwd_path=?
# 6  The manual section number that documents the format of /etc/passwd
passwd_file_section=?
# 7  The manual section number for system administration commands
admin_section=?
# 8  The ls option that sorts by file size, largest first
ls_size_option=?
# 9  The ls option that sorts by modification time, newest first
ls_time_option=?
# 10 The command that changes user password expiry information (find it with apropos)
expiry_command=?
# 11 The command that shows help for Bash builtins such as cd
builtin_help_command=?
# 12 The key combination that searches your command history backwards
history_search_key=?
# 13 The key combination that suspends the foreground program
suspend_key=?
# 14 The key combination that sends end-of-input (and logs out at an empty prompt)
eof_key=?
# 15 The hidden word in do-not-cat-me.txt (recover your terminal afterwards!)
hidden_word=?
TXT

echo "Lab ready in $LAB. Answer the questions in $LAB/answers.txt, then run: bash check.sh"
