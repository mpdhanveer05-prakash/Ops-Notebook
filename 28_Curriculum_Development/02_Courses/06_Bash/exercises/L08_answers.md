# C06-L08 Knowledge check: answers

1. **b).** With an unquoted delimiter the shell expands `$host` in the body. Unless the script happens to have a variable called `host`, it is empty, so the file contains `proxy_set_header Host ;`, a valid-looking but wrong config. Use `<<'EOF'` for literal text, or escape it: `\$host`.

2. ```bash
   tmp=""
   cleanup() {
     local status=$?
     [[ -n $tmp ]] && rm -rf -- "$tmp"
     exit "$status"
   }
   trap cleanup EXIT
   trap 'exit 130' INT
   tmp=$(mktemp -d)
   ```
   The `INT` handler exits with 130 (128 + SIGINT), which runs the `EXIT` trap; `cleanup` saves `$?` before running anything else.

3. **A `flock` lock is attached to an open file descriptor and the kernel releases it automatically when the descriptor is closed, which always happens when the process ends, even after SIGKILL or a crash.** A "lock file exists" scheme depends on the script deleting the file at the end; if the script is killed or crashes, the file remains and every later run believes another run is active until someone removes it by hand.

4. **`ln -sfn` is not atomic: it removes the old `current` link and then creates the new one.** A request that arrives between the two system calls finds no `current` and fails. Create the new link under a temporary name and rename it over the old one, which is a single atomic operation:
   ```bash
   ln -s releases/1.2.0 current.tmp.$$
   mv -T current.tmp.$$ current
   ```

5. ```bash
   for ((attempt = 1; attempt <= 5; attempt++)); do
     curl --fail -sS --max-time 10 -o out "$url" && break
     if ((attempt == 5)); then echo "giving up after 5 attempts" >&2; exit 1; fi
     delay=$(awk -v a="$attempt" -v r="$RANDOM" 'BEGIN { printf "%.2f", 2^(a-1) + (r % 50) / 100 }')
     sleep "$delay"
   done
   ```

6. **b).** `timeout` exits 124 when the time limit was reached and it sent the signal (SIGTERM by default). If the command finishes in time, `timeout` returns the command's own status. (With `-k`, a command that also had to be SIGKILLed gives 137.)

7. **The `mv` crosses filesystems when `/tmp` is a separate filesystem (often `tmpfs`), so it becomes a copy followed by a delete: slow, and not atomic; a crash can leave a half-copied release.** Also, `/tmp` may be `noexec` or cleaned by systemd-tmpfiles while the script runs, and fills a small RAM-backed filesystem. Fix: `mktemp -d "$ROOT/.switch-tmp.XXXXXX"`, a temporary directory on the same filesystem as `releases/`.

8. `logger -t brewbase-backup "backup finished"` and `journalctl -t brewbase-backup --since today`.

9. **A script is idempotent when running it again, after success or after a partial failure, leads to the same final state and changes nothing more.** It achieves that by checking before each change: `id "$user" >/dev/null 2>&1 || useradd "$user"`; `grep -qxF "$line" "$file" || echo "$line" >> "$file"`; `[[ $(readlink current) == releases/1.2.0 ]] || switch_to 1.2.0`; `mkdir -p`.
