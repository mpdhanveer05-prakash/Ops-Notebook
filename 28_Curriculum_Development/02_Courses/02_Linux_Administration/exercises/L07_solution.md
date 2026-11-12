# C02-L07 Practical assignment: reference solution

Open only after you have a complete answer of your own. Ubuntu 24.04 (identical on Rocky 9).

## reports-access.sh

```bash
#!/usr/bin/env bash
# Build /srv/brewbase-reports to the written policy. Safe to run again.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

getent group ops >/dev/null       || groupadd ops
id brewbase >/dev/null 2>&1       || useradd -r -s /usr/sbin/nologin brewbase
id meera >/dev/null 2>&1          || useradd -m meera

top=/srv/brewbase-reports
install -d -o root     -g ops -m 0750 "$top"
install -d -o brewbase -g ops -m 2750 "$top/daily"
install -d -o root     -g ops -m 3770 "$top/templates"

# Traverse-only exceptions on the top directory.
setfacl -m u:brewbase:x,u:meera:x "$top"

# daily/: Meera reads now and later; new reports readable by ops whatever the umask.
setfacl -m u:meera:rx "$top/daily"
setfacl -d -m u::rwx,g::rx,u:meera:rx,o::--- "$top/daily"
setfacl -R -m u:meera:rX "$top/daily"      # existing files, if any

# templates/: team pattern; new files stay group-writable.
setfacl -d -m u::rwx,g::rwx,o::--- "$top/templates"

ls -ld "$top" "$top/daily" "$top/templates"
getfacl -p "$top/daily" "$top/templates"
```

`getfacl -p` keeps the leading `/` and suppresses the warning. Note that `install -d` resets the mode of an existing directory, which is what makes the script idempotent; it does not touch ACL entries.

## Mapping table

| Policy line | Mechanism | Why |
|---|---|---|
| `brewbase` creates reports in `daily/` | Owner of `daily/`, `rwx`; traverse ACL `u:brewbase:x` on the top directory | One writer, so ownership is simplest; it is not in `ops`, so it needs an explicit traverse right on the parent |
| `brewbase` must not change `templates/` | It falls into "other" (`---`) on `templates/` | No extra rule needed; verified by test |
| `ops` reads everything | Group `ops` on all three directories with `r-x`, default `g::rx` on `daily/` | Role → group |
| Reports keep group `ops` | setgid on `daily/` | Otherwise files get `brewbase`'s primary group |
| Reports readable despite `umask 077` | Default ACL on `daily/` | A default ACL replaces the umask for new entries |
| `ops` edits templates, cannot delete others' | `templates/` `3770` + default `g::rwx` | setgid + sticky + group-writable defaults |
| `meera` reads `daily/` only, including future reports | Named-user ACL (access and default) on `daily/`, traverse-only on the top | Single-person exception → ACL, not a group |
| Everyone else nothing | `o::---` everywhere, default `o::---` | Least privilege |

## Tests (expected results)

```bash
t=/srv/brewbase-reports
sudo runuser -u brewbase -- bash -c "umask 077; echo report > $t/daily/r1.txt" && echo OK1   # succeeds
sudo runuser -u asha  -- cat $t/daily/r1.txt                     # succeeds (ops)
sudo runuser -u meera -- cat $t/daily/r1.txt                     # succeeds (ACL)
sudo runuser -u asha  -- bash -c "echo t > $t/templates/t1.txt"  # succeeds
sudo runuser -u ravi  -- bash -c "echo more >> $t/templates/t1.txt"  # succeeds (group write via default ACL)
sudo runuser -u ravi  -- rm $t/templates/t1.txt                  # fails: Operation not permitted (sticky)
sudo runuser -u meera -- ls $t/templates                         # fails: Permission denied
sudo runuser -u meera -- ls $t                                   # fails: no r on the top directory
sudo runuser -u brewbase -- bash -c "echo x > $t/templates/b.txt" # fails: other has no access
sudo runuser -u tom   -- cat $t/daily/r1.txt                     # fails: no x on the top directory
sudo runuser -u asha  -- bash -c "echo x >> $t/daily/r1.txt"     # fails: ops has read only in daily/
```

`ls -l $t/daily/r1.txt` shows `-rw-r-----+ 1 brewbase ops`: the umask 077 was ignored because of the default ACL, and `getfacl` shows `user:meera:r-x  #effective:r--` (the mask `r--` comes from the requested mode 666 intersected with the default entries).

## Marking notes

- Accept ACLs instead of ownership for `brewbase` on `daily/` (for example root-owned with `u:brewbase:rwx` and a default for it), as long as the tests pass and the table explains the choice.
- Accept `2770` on `daily/` only if the answer explains why `ops` needs to write there; the policy says read, so `2750` is the better answer.
- Reject: Meera or `brewbase` added to `ops`; any `o+r`, `o+x` or world-writable mode; a solution that passes only because files were created with `umask 002`.
- The idempotency criterion fails if the script uses `mkdir` without `-p` and errors on the second run, or appends duplicate lines anywhere.
