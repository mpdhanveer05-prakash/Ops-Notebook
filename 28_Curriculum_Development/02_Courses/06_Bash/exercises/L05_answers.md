# C06-L05 Knowledge check: answers

1. **b).** Functions hand back data by printing it; the caller captures it: `newest=$(newest_backup "$dir")`. `return` only sets an exit status (0-255, a number); `exit` would end the whole script; exporting is unnecessary because the function already runs in the same shell, and it couples caller and function through a global name.

2. ```bash
   is_level() {
     case $1 in
       DEBUG|INFO|WARN|ERROR) return 0 ;;
       *) return 1 ;;
     esac
   }
   if is_level "$level"; then echo "ok"; else echo "bad level: $level" >&2; fi
   ```
   The function's exit status is the answer; `if` tests it directly.

3. **A function sees the local variables of its caller.** Example: `main` declares `local count=0` and calls `helper`, which does `count=5` without `local`. That assignment changes `main`'s `count` (not a global), because Bash looks up names through the chain of active function calls. If `helper` is later called from elsewhere, the same line changes a different variable, or creates a global. Declaring `local count` in `helper` isolates it.

4. ```bash
   quiet=0 timeout=10
   while getopts ':qt:' opt; do
     case $opt in
       q) quiet=1 ;;
       t) timeout=$OPTARG ;;
       :) echo "option -$OPTARG needs a value" >&2; exit 2 ;;
       ?) echo "unknown option -$OPTARG" >&2; exit 2 ;;
     esac
   done
   shift $((OPTIND - 1))
   ```

5. **With `bb-logs --service` alone, `$2` is empty, so `service` becomes empty and `shift 2` fails** (in Bash, `shift 2` with one argument left returns an error and shifts nothing), so the loop sees `--service` again forever or the parser misbehaves. **With `--service --level ERROR logs`, the service becomes `--level`**, then `ERROR` is treated as an operand: wrong results, possibly exit 0. Check the value first (`[[ -n ${2-} && $2 != -* ]]`) and exit 2 with a message.

6. **b).** When a file is run, `$0` is its path and `BASH_SOURCE[0]` is the same path. When it is sourced, `$0` is the calling script (or `bash` interactively) while `BASH_SOURCE[0]` is the library.

7. **Because callers act differently on them.** "No matching lines" (1) is a valid answer: a cron job that alerts only when errors exist should stay quiet. "Invalid option" (2) means the job itself is broken and someone must fix it. Example: `bb-logs -l ERROR "$dir" > errors.txt; case $? in 0) mail_report errors.txt ;; 1) : ;; *) alert "bb-logs job broken" ;; esac`. If both were 1, a typo in the cron line would look like "no errors" forever.

8. ```bash
   run() {
     printf '%s: running:' "${0##*/}" >&2
     printf ' %q' "$@" >&2
     printf '\n' >&2
     "$@"
   }
   run cp -- "my file.txt" /tmp/
   ```
   `"$@"` runs the command with every argument exactly as given; `%q` shows them unambiguously in the log. The function's exit status is that of the command, so callers can test it.
