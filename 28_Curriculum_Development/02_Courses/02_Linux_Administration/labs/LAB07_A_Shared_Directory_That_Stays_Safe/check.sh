#!/usr/bin/env bash
# C02-LAB07 check: try 12 operations as four users and confirm each one succeeds or fails as the policy says,
# then check ownership, mode and that nothing is world-writable. Ubuntu 24.04 or Rocky Linux 9.
#   sudo bash check.sh            check your work (re-runs itself with sudo)
#   sudo bash check.sh --cleaned  confirm cleanup.sh removed everything
# Prints PASS/FAIL lines; exits 0 only if everything passes. Test files it creates are removed at the end.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

shared=/srv/brewbase-shared
state=/var/lib/c02-lab07
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  [[ -e $shared ]] && fail "$shared still exists" || pass "$shared is gone"
  [[ -e $state ]] && fail "$state still exists" || pass "$state is gone"
  exit $((fails > 0))
fi

for u in asha ravi meera tom; do
  id "$u" >/dev/null 2>&1 || { echo "FAIL user $u does not exist: run setup.sh first"; exit 1; }
done
[[ -d $shared ]] || { echo "FAIL $shared does not exist: build it as described in README.md"; exit 1; }

# as USER CMD...: run one shell command as USER with a deliberately unhelpful umask (022), quietly.
as() { local u=$1; shift; runuser -u "$u" -- bash -c "umask 022; $*" >/dev/null 2>&1; }
expect() {   # expect allow|deny "description" USER "command"
  local want=$1 what=$2 u=$3 cmd=$4
  if as "$u" "$cmd"; then got=allow; else got=deny; fi
  if [[ $got == "$want" ]]; then pass "$what ($want)"; else fail "$what: expected $want, got $got"; fi
}

tag="c02lab07-$$"
f_asha="$shared/$tag-asha.txt"
d_asha="$shared/$tag-dir"

# Structure.
read -r owner group mode < <(stat -c '%U %G %a' "$shared")
[[ $owner == root ]] && pass "$shared is owned by root" || fail "$shared is owned by '$owner', expected root"
[[ $group == ops ]] && pass "$shared has group ops" || fail "$shared has group '$group', expected ops"
(( 8#$mode & 8#2000 )) && pass "setgid bit is set" || fail "setgid bit is not set (mode $mode)"
(( 8#$mode & 8#1000 )) && pass "sticky bit is set" || fail "sticky bit is not set (mode $mode)"
(( 8#$mode & 8#0007 )) && fail "other class has permissions (mode $mode); others must have none" \
                       || pass "other class has no permissions"
getfacl -p "$shared" 2>/dev/null | grep -q '^user:meera:r-x' && pass "access ACL gives meera r-x" \
  || fail "no access ACL entry user:meera:r-x on $shared"
getfacl -p "$shared" 2>/dev/null | grep -q '^default:user:meera:r' && pass "default ACL covers meera for new files" \
  || fail "no default ACL entry for meera: files created later will not be readable by her"

# The 12 operations.
expect allow " 1 asha creates a file"                      asha  "echo 'espresso 2.40' > '$f_asha'"
if [[ -e $f_asha ]]; then
  g=$(stat -c %G "$f_asha")
  [[ $g == ops ]] && pass " 2 the new file belongs to group ops" || fail " 2 the new file belongs to group '$g', expected ops"
else
  fail " 2 cannot check the group: asha's file was not created"
fi
expect allow " 3 ravi edits asha's file (umask 022 was in force)" ravi "echo 'flat white 3.10' >> '$f_asha'"
expect deny  " 4 ravi deletes asha's file"                 ravi  "rm -f '$f_asha'"
expect allow " 5 asha creates a subdirectory"              asha  "mkdir '$d_asha'"
if [[ -d $d_asha ]]; then
  [[ $(stat -c %G "$d_asha") == ops && -g $d_asha ]] && pass " 5b the subdirectory has group ops and setgid" \
    || fail " 5b the subdirectory does not have group ops with setgid"
fi
expect allow " 6 meera lists the directory"                meera "ls '$shared'"
expect allow " 7 meera reads asha's new file"              meera "cat '$f_asha'"
expect deny  " 8 meera changes asha's file"                meera "echo x >> '$f_asha'"
expect deny  " 9 meera creates a file"                     meera "touch '$shared/$tag-meera.txt'"
expect deny  "10 tom lists the directory"                  tom   "ls '$shared'"
expect deny  "11 tom reads asha's file by its full path"   tom   "cat '$f_asha'"
expect allow "12 asha deletes her own file"                asha  "rm -f '$f_asha' && rmdir '$d_asha'"

# Nothing under the directory may be world-writable (sticky directories included).
ww=$(find "$shared" -perm -0002 -print 2>/dev/null | head -n 3)
[[ -z $ww ]] && pass "nothing under $shared is world-writable" || fail "world-writable paths: $ww"

rm -rf "$f_asha" "$d_asha" "$shared/$tag-meera.txt"
if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
