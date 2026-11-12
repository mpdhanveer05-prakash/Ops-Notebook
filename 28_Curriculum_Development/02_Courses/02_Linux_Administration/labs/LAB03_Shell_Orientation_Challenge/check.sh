#!/usr/bin/env bash
# C02-LAB03 answer checker (ubu1). Prints PASS or MISS per question and a final PASS/FAIL line.
# Success: at least 13 of 15 correct (exit 0); otherwise exit 1.
#   bash check.sh            check ~/c02-lab03/answers.txt
#   bash check.sh --cleaned  check that cleanup.sh removed ~/c02-lab03
set -euo pipefail
LAB="${C02_LAB03_DIR:-$HOME/c02-lab03}"
NEEDED=13

if [[ "${1:-}" == --cleaned ]]; then
  if [[ -e "$LAB" ]]; then echo "FAIL $LAB still exists"; exit 1; fi
  echo "PASS $LAB removed"; exit 0
fi
[[ -f "$LAB/answers.txt" ]] || { echo "FAIL $LAB/answers.txt not found: run setup.sh first"; exit 1; }

get() { # the value for key $1, trimmed
  tr -d '\r' < "$LAB/answers.txt" | sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" | head -n 1 | sed 's/[[:space:]]*$//'
}
lower() { tr '[:upper:]' '[:lower:]'; }
keyname() { # normalise "Ctrl+R", "ctrl-r", "^R", "Control R", "C-r" to "ctrl-r"
  lower | sed -e 's/control/ctrl/; s/[[:space:]]//g; s/^\^/ctrl-/; s/^c-/ctrl-/; s/ctrl+/ctrl-/; s/^ctrl\([a-z]\)$/ctrl-\1/'
}
score=0
ok()   { echo "PASS $1"; score=$((score + 1)); }
miss() { echo "MISS $1"; }
same_file() { [[ -n $1 && -n $2 && "$(realpath -e -- "$1" 2>/dev/null)" == "$(realpath -e -- "$2" 2>/dev/null)" ]]; }

# 1 login shell: compare with the account database, following links (/bin/bash and /usr/bin/bash are one file)
user_name=$(id -un)
want=$(getent passwd "$user_name" | cut -d: -f7)
v=$(get login_shell)
if same_file "$v" "$want"; then ok "1 login_shell is $want"; else miss "1 login_shell: '$v' (hint: echo \$SHELL)"; fi

# 2 shells listed in /etc/shells
want=$(grep -c '^/' /etc/shells || true)
v=$(get shells_count | tr -dc '0-9')
if [[ $v == "$want" ]]; then ok "2 shells_count is $want"; else miss "2 shells_count: '$v' (hint: count the lines that start with /)"; fi

# 3 cd
v=$(get cd_type | lower)
if [[ $v == builtin || $v == "shell builtin" ]]; then ok "3 cd is a shell builtin"; else miss "3 cd_type: '$v' (hint: type cd)"; fi

# 4 echo: both a builtin and a file
v=$(get echo_type | lower)
if [[ $v == both || ( $v == *builtin* && ( $v == *file* || $v == */* ) ) ]]; then ok "4 echo is both a builtin and a file"; else miss "4 echo_type: '$v' (hint: type -a echo)"; fi

# 5 passwd program
want=$(command -v passwd || echo /usr/bin/passwd)
v=$(get passwd_path)
if same_file "$v" "$want"; then ok "5 passwd_path is $want"; else miss "5 passwd_path: '$v' (hint: command -v passwd)"; fi

# 6, 7 manual sections
v=$(get passwd_file_section | tr -dc '0-9')
if [[ $v == 5 ]]; then ok "6 /etc/passwd's format is in section 5"; else miss "6 passwd_file_section: '$v' (hint: man -f passwd)"; fi
v=$(get admin_section | tr -dc '0-9')
if [[ $v == 8 ]]; then ok "7 administration commands are section 8"; else miss "7 admin_section: '$v' (hint: man man)"; fi

# 8, 9 ls options (case matters: -s and -S are different options)
v=$(get ls_size_option)
if [[ $v == -S || $v == --sort=size ]]; then ok "8 ls -S sorts by size"; else miss "8 ls_size_option: '$v' (hint: ls --help | less, search with /size)"; fi
v=$(get ls_time_option)
if [[ $v == -t || $v == --sort=time ]]; then ok "9 ls -t sorts by time"; else miss "9 ls_time_option: '$v' (hint: man ls, search with /modification)"; fi

# 10, 11 commands
v=$(get expiry_command | lower)
if [[ $v == chage ]]; then ok "10 chage changes password expiry"; else miss "10 expiry_command: '$v' (hint: apropos expiry)"; fi
v=$(get builtin_help_command | lower)
if [[ $v == help ]]; then ok "11 help documents builtins"; else miss "11 builtin_help_command: '$v' (hint: man cd says there is no page)"; fi

# 12-14 keys
v=$(get history_search_key | keyname)
if [[ $v == ctrl-r ]]; then ok "12 Ctrl+R searches history"; else miss "12 history_search_key: '$v'"; fi
v=$(get suspend_key | keyname)
if [[ $v == ctrl-z ]]; then ok "13 Ctrl+Z suspends"; else miss "13 suspend_key: '$v'"; fi
v=$(get eof_key | keyname)
if [[ $v == ctrl-d ]]; then ok "14 Ctrl+D sends end of input"; else miss "14 eof_key: '$v'"; fi

# 15 hidden word: read it from the file itself
want=$(sed -n 's/^.*the hidden word is: \([a-z]*\).*$/\1/p' "$LAB/do-not-cat-me.txt" 2>/dev/null | head -n 1)
v=$(get hidden_word | lower)
if [[ -n $want && $v == "$want" ]]; then ok "15 hidden_word is $want"; else miss "15 hidden_word: '$v' (hint: cat -v do-not-cat-me.txt, then reset)"; fi

if (( score >= NEEDED )); then
  echo "PASS score $score/15 ($NEEDED needed)"
  exit 0
fi
echo "FAIL score $score/15 ($NEEDED needed)"
exit 1
