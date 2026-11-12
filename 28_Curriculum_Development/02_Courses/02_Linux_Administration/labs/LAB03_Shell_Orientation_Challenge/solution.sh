#!/usr/bin/env bash
# C02-LAB03 reference solution (ubu1): the commands a learner uses to find each answer, then answers.txt.
set -euo pipefail
LAB="${C02_LAB03_DIR:-$HOME/c02-lab03}"
[[ -e "$LAB/.c02-lab03" ]] || { echo "FAIL run setup.sh first" >&2; exit 1; }

login_shell=$(getent passwd "$(id -un)" | cut -d: -f7)   # what echo $SHELL shows after login
shells_count=$(grep -c '^/' /etc/shells || true)          # cat /etc/shells, count the paths
type cd                                                    # cd is a shell builtin
type -a echo                                               # a builtin and /usr/bin/echo
passwd_path=$(command -v passwd)                           # /usr/bin/passwd
man -f passwd 2>/dev/null || true                          # passwd (1), passwd (5)
apropos expiry 2>/dev/null || true                         # chage (1) - change user password expiry information
# cat -v shows control characters as ^[ instead of obeying them, so the terminal is not garbled:
hidden_word=$(cat -v "$LAB/do-not-cat-me.txt" | sed -n 's/^.*the hidden word is: \([a-z]*\).*$/\1/p' | head -n 1)

cat > "$LAB/answers.txt" <<EOF
# C02-LAB03 answers (reference solution)
login_shell=$login_shell
shells_count=$shells_count
cd_type=builtin
echo_type=both
passwd_path=$passwd_path
passwd_file_section=5
admin_section=8
ls_size_option=-S
ls_time_option=-t
expiry_command=chage
builtin_help_command=help
history_search_key=Ctrl+R
suspend_key=Ctrl+Z
eof_key=Ctrl+D
hidden_word=$hidden_word
EOF
echo "answers written to $LAB/answers.txt"
