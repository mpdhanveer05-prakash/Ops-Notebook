#!/usr/bin/env bash
# C02-LAB04 checker: validates ~/c02-lab04/map-<hostname>.txt against the live system (ubu1 or rocky1).
# Each of the 12 items must name the right path, and its type and owner must match what the system reports.
#   bash check.sh            check this host's map
#   bash check.sh --cleaned  check that cleanup.sh removed ~/c02-lab04
# Items that cannot exist on this machine (for example no /boot kernel inside a container) print SKIP.
set -euo pipefail
LAB="${C02_LAB04_DIR:-$HOME/c02-lab04}"
host=$(hostname -s)
map="$LAB/map-$host.txt"

if [[ "${1:-}" == --cleaned ]]; then
  if [[ -e "$LAB" ]]; then echo "FAIL $LAB still exists"; exit 1; fi
  echo "PASS $LAB removed"; exit 0
fi
[[ -f "$map" ]] || { echo "FAIL $map not found: run setup.sh on this host first"; exit 1; }

fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
skip() { echo "SKIP $*"; }

get() { tr -d '\r' < "$map" | sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" | head -n 1 | sed 's/[[:space:]]*$//'; }
actual_type() { # type of the path itself (links are not followed)
  case "$(stat -c %F -- "$1")" in
    "regular file"|"regular empty file") echo regular ;;
    directory) echo directory ;;
    "symbolic link") echo link ;;
    "block special file") echo block ;;
    "character special file") echo character ;;
    socket) echo socket ;;
    fifo) echo pipe ;;
    *) echo unknown ;;
  esac
}
norm_type() {
  case "$(tr '[:upper:]' '[:lower:]' <<< "$1")" in
    regular|file|"regular file"|-) echo regular ;;
    directory|dir|d) echo directory ;;
    link|symlink|"symbolic link"|l) echo link ;;
    block|"block device"|b) echo block ;;
    character|char|"character device"|c) echo character ;;
    socket|s) echo socket ;;
    pipe|fifo|p) echo pipe ;;
    *) echo "?$1" ;;
  esac
}

# check_item KEY DESCRIPTION PREDICATE-FUNCTION
check_item() {
  local key=$1 desc=$2 pred=$3 line path typ owner
  line=$(get "$key")
  if [[ -z $line || $line == "?" ]]; then fail "$key ($desc): no answer"; return; fi
  IFS='|' read -r path typ owner <<< "$line"
  path=${path%/}; [[ -z $path ]] && path=/
  if [[ $path != /* ]]; then fail "$key: '$path' is not an absolute path"; return; fi
  if [[ ! -e $path && ! -L $path ]]; then fail "$key: $path does not exist on $host"; return; fi
  if ! "$pred" "$path"; then fail "$key: $path is not $desc"; return; fi
  local want_t want_o
  want_t=$(actual_type "$path"); want_o=$(stat -c %U -- "$path")
  if [[ $(norm_type "${typ:-}") != "$want_t" ]]; then fail "$key: $path is a '$want_t', not '${typ:-}' (ls -ld $path)"; return; fi
  if [[ ${owner:-} != "$want_o" ]]; then fail "$key: $path is owned by '$want_o', not '${owner:-}'"; return; fi
  pass "$key: $path | $want_t | $want_o"
}

same() { [[ "$(realpath -m -- "$1")" == "$(realpath -m -- "$2")" ]]; }
is_sshd_config() { same "$1" /etc/ssh/sshd_config; }
is_system_log()  { [[ $1 == /var/log/syslog || $1 == /var/log/messages ]]; }
is_kernel()      { same "$1" "/boot/vmlinuz-$(uname -r)"; }
is_self_status() { [[ $1 =~ ^/proc/(self|thread-self|[0-9]+)/status$ ]]; }
is_root_device() { same "$1" "$root_src"; }
is_docs_dir()    { same "$1" /usr/share/doc; }
is_temp_dir()    { [[ $1 == /tmp ]]; }
is_os_release()  { [[ $1 == /etc/os-release || $1 == /usr/lib/os-release ]]; }
is_bash()        { same "$1" /usr/bin/bash; }
is_bin_dir()     { [[ $1 == /bin ]]; }
is_null()        { [[ $1 == /dev/null ]]; }
is_run_socket()  { [[ $1 == /run/* && -S $1 ]]; }

echo "Checking $map on $host"
if [[ -e /etc/ssh/sshd_config ]]; then check_item sshd_config "the SSH server configuration" is_sshd_config; else skip "sshd_config: no SSH server installed here"; fi
if [[ -e /var/log/syslog || -e /var/log/messages ]]; then check_item system_log "/var/log/syslog or /var/log/messages" is_system_log; else skip "system_log: this machine keeps no text system log"; fi
if [[ -e "/boot/vmlinuz-$(uname -r)" ]]; then check_item kernel "the running kernel /boot/vmlinuz-$(uname -r)" is_kernel; else skip "kernel: /boot/vmlinuz-$(uname -r) not present (container?)"; fi
check_item self_status "a /proc/<pid or self>/status file" is_self_status
root_src=$(findmnt -no SOURCE / 2>/dev/null || true)
if [[ $root_src == /dev/* && -e $root_src ]]; then check_item root_device "the device of / ($root_src)" is_root_device; else skip "root_device: / is not mounted from a device file here (${root_src:-unknown})"; fi
check_item docs_dir "/usr/share/doc" is_docs_dir
check_item temp_dir "/tmp" is_temp_dir
check_item os_release "/etc/os-release" is_os_release
check_item bash_program "the bash program" is_bash
check_item bin_dir "/bin" is_bin_dir
check_item null_device "/dev/null" is_null
sockets=$(find /run -maxdepth 3 -type s 2>/dev/null || true)
if [[ -n $sockets ]]; then check_item run_socket "a socket under /run" is_run_socket; else skip "run_socket: no sockets under /run here"; fi

if (( fails > 0 )); then echo "RESULT: $fails item(s) wrong"; exit 1; fi
echo "RESULT: all checks passed"
