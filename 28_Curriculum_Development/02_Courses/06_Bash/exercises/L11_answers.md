# C06-L11 Knowledge check: answers

1. **The `[database]` section:** its header line, every line after it, and the next line that starts with `[` (the following section's header), because ranges are inclusive. If `[database]` is the last section, it prints to the end of the file. `-n` suppresses everything else.

2. `sed -i.orig 's|http://|https://|g' links.txt` - `-i.orig` keeps the backup, `|` avoids escaping the slashes, `g` replaces every occurrence on a line.

3. **`&` in the replacement means "the whole match"**, so `price=350` becomes `price=350 EUR price=350 more` - probably not what was intended. To insert a literal ampersand write `\&`. (`\1` correctly inserts `350`.)

4. **c) `sed -i.bak 's/a/b/' f`.** GNU sed reads `-i` with an attached suffix; BSD sed requires a suffix argument and accepts it attached too. (a) fails on BSD (the script is taken as the suffix); (b) fails on GNU (`''` is taken as the script); (d) is GNU only.

5. **Each run appends another `MaxSessions` line,** so the file collects duplicates; sshd uses the *first* occurrence, so a later edit of the last line has no effect and readers are misled. Idempotent version:
   ```bash
   if grep -qE '^[[:space:]]*MaxSessions[[:space:]]' /etc/ssh/sshd_config; then
     sed -i.bak -E 's/^[[:space:]]*MaxSessions[[:space:]].*/MaxSessions 20/' /etc/ssh/sshd_config
   else
     echo 'MaxSessions 20' >> /etc/ssh/sshd_config
   fi
   ```
   Then validate with `sshd -t` before reloading (C02-L19). (Real sshd configs can have `Match` blocks, where position matters - one reason configuration management is preferred.)

6. Examples: a grouped card `4111 1111 1111 1111` or `4111-1111-1111-1111` is not matched (no separators allowed); a 15-digit American Express number is missed; and a 20-digit request ID or a 17-digit timestamp would have its first 16 digits replaced (no boundaries), leaving a confusing fragment. (Also: it is ERE syntax, so it needs `-E`.)

7. Risks: it changes *every* `image:` line, including other services and commented examples; `.*` can swallow trailing comments; it cannot target `services.orders.image` by path; and there is no validation that the result is still a valid Compose file. Better: `yq -i '.services.orders.image = "orders-api:1.5"' docker-compose.yml` (C06-L16), followed by `docker compose config -q`.

8. It prints the file without comment lines (starting with `#`) and without empty lines - the **effective** directives. Distribution configs are often 80% comments; stripping them shows what is actually set in a few lines. (Comments indented with spaces are kept; `/^[[:space:]]*#/d` removes those too.)
