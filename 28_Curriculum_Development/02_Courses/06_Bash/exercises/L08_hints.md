# C06-L08 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: the here-doc</summary>

Put it in a function `render NAME PORT` that prints the config with `cat <<EOF ... EOF`. Use `$1` and `$2` for your values and write NGINX's variables as `\$uri` so they stay literal. Test it alone: `render brewbase.test 8080`.
</details>

<details><summary>Hint 2: order of operations</summary>

Validate arguments; check the directory; take the lock (`exec 9>"$out.lock"; flock --nonblock 9 || die 3 ...`); set the traps; create the temporary file with `mktemp "$dir/.${out##*/}.XXXXXX"`; render into it; then decide.
</details>

<details><summary>Hint 3: idempotency</summary>

`cmp -s "$tmp" "$out"` is true when the files are identical. If so, print "already up to date" and return; the trap removes the temporary file and `$out` is untouched.
</details>

<details><summary>Hint 4: the atomic write</summary>

`chmod 0644 "$tmp"` (mktemp creates 0600 files), then `mv -f -- "$tmp" "$out"`. Set `tmp=""` afterwards so cleanup does not try to remove it.
</details>

<details><summary>Hint 5: testing an interruption</summary>

Add a temporary `sleep 10` after rendering, start the script, press Ctrl+C, and list the directory with `ls -A`: no `.brewbase.conf.*` file should remain. Remove the `sleep` afterwards.
</details>
