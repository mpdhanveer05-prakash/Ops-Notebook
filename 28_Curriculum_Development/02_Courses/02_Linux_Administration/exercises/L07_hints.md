# C02-L07 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: start with traversal</summary>

Before any subdirectory matters, every identity that must reach `daily/` needs `x` on `/srv/brewbase-reports` itself. Which identities are not covered by the directory's owner or group? They need a named-user ACL with `x` only (traverse, not list).
</details>

<details><summary>Hint 2: who owns daily/?</summary>

The service writes there, and it is the only writer. Making `brewbase` the owner of `daily/` and `ops` its group (read and search only) is simpler than giving `brewbase` an ACL. Do you want new reports to keep the `ops` group? Then which special bit does `daily/` need?
</details>

<details><summary>Hint 3: the umask 077 trap</summary>

A report created with `umask 077` would normally be `rw-------`, unreadable by `ops` and `meera`. A **default ACL** on `daily/` replaces the umask for new files. Which default entries do you need for the owning group and for Meera?
</details>

<details><summary>Hint 4: templates/</summary>

This is the shared team directory pattern from section 4.10 without the auditor: group `ops`, setgid, sticky, a default ACL that keeps files group-writable, others nothing. Check that `brewbase` falls into "other" there.
</details>

<details><summary>Hint 5: idempotent commands</summary>

`install -d -o OWNER -g GROUP -m MODE DIR` creates a directory or fixes an existing one in one step. `setfacl -m` and `setfacl -d -m` can be run repeatedly with the same result. Avoid `mkdir` without `-p` and avoid appending to files.
</details>

<details><summary>Hint 6: testing</summary>

`sudo runuser -u brewbase -- bash -c 'umask 077; echo test > /srv/brewbase-reports/daily/t.txt'` creates a test file as the service. Then `sudo runuser -u meera -- cat ...`. `runuser` works even though `brewbase` has a `nologin` shell, because `-u` runs the command directly.
</details>
