# C05-L11 Knowledge check: answers

1. **`string.Template`** is enough for flat substitution of a few values into a line or a short file, with no repetition or optional parts (a notification message, a one-line command). **Jinja2** adds loops (one `server` line per upstream host), conditions (optional `weight=`, optional TLS block), filters (`upper`, `default`, `join`, `tojson`), whitespace control and `StrictUndefined` - the things real configuration files need.

2. Jinja2's default `Undefined` renders an empty string, so the line becomes `proxy_read_timeout s;`. Nothing fails during generation; NGINX rejects the file when it is tested or reloaded (`invalid value "s"`), possibly in the middle of a deployment. Creating the environment with `Environment(..., undefined=StrictUndefined)` makes rendering raise `UndefinedError: 'proxy_read_timeout' is undefined` inside the generator instead.

3. Values checked with PyYAML 6.0.2:
   - `country: NO` → `False` (boolean). Write `country: "NO"`.
   - `version: 1.10` → `1.1` (float). Write `version: "1.10"`.
   - `umask: 022` → `18` (octal 22). Write `umask: "022"` and convert deliberately in code with `int(v, 8)` if you need the number.
   - `backup_time: 02:30` → the string `'02:30'` in PyYAML, because its base-60 rule does not accept a leading zero - but `2:30` would become `150` and `12:30` becomes `750`. Write `backup_time: "02:30"` so the meaning does not depend on the digits.
   - `enabled: on` → `True`. If you meant a boolean, write `true`; if you meant the word, `"on"`.

4. `servers` → `[p1, p2]` (lists are replaced). `db` → `{host: pg, pool: 30}` (mappings merge key by key; the environment wins on `pool`, `host` is inherited). Appending lists would give prod `[a, p1, p2]` - a base server in the production upstream - and there would be no way to remove an inherited item.

5. `open(path, "w")` first **truncates** the file to zero bytes and then writes. Between those moments (or forever, if the script crashes, is killed or the disk is full) the file is empty or partial; a service that reloads, or a health check that reads it, sees a broken configuration. The alternative: write the full content to a temporary file in the **same directory**, close it, then `os.replace(tmp, path)`, which renames it over the old file in one atomic step. A rename is atomic only within one filesystem; from `/tmp` to `/etc` it can fail with `EXDEV` ("Invalid cross-device link"), and a copy instead would not be atomic.

6. The generator **rewrites the file on every run** even when the content is the same, so the modification time changes and NGINX reloads every 10 minutes, dropping long connections. Fix: compare the rendered content with the existing file and write only when different (atomically). Prove it by running the generator twice and checking that the second run reports `unchanged` and `stat -c %Y file` (modification time) did not change; the reload log then stays quiet.

7. `-12,4`: the hunk covers **4 lines starting at line 12** of the old file. `+12,5`: in the new file the same region is **5 lines starting at line 12**. The hunk therefore adds one more line than it removes.

8. PyYAML silently keeps the **last** value, so `log_level` is `debug`, with no warning. The YAML specification requires unique keys. `yamllint` (rule `key-duplicates`) reports it, ruamel.yaml raises `DuplicateKeyError` when loading, and editors with a YAML language server usually underline it.
