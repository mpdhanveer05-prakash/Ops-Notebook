# C02-L08 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: structure of the runbook</summary>

One section per question, always in the same shape: **Ask** (the question), **Run** (Ubuntu / Rocky commands), **Look for** (what a positive finding looks like, with an example line), **Fix pattern** (narrowest change). Section 4.2 of the lesson is your skeleton; section 9 gives the "look for" examples.
</details>

<details><summary>Hint 2: commands that differ between the distributions</summary>

Only a few: the MAC tools (`getenforce`, `ls -Z`, `ausearch`, `restorecon` on Rocky; `aa-status`, `journalctl -k -g apparmor` on Ubuntu), the SSH service name (`ssh` vs `sshd`) and the text log files (`auth.log` vs `secure`). Everything else (`namei`, `stat`, `getfacl`, `findmnt`, `lsattr`, `id`, `/proc/PID/status`) is identical.
</details>

<details><summary>Hint 3: when the fault is unknown</summary>

Start with the identity and the exact error text. `Operation not permitted` or `Read-only file system` sends you to question 5 first. A `+` in `ls -l` means "read the ACL". A 403 on rocky1 with good modes means "read the AVCs".
</details>

<details><summary>Hint 4: the evidence line</summary>

The note is convincing when one line of output proves the cause on its own, for example `drwx------ root root brewbase` from `namei`, `Groups: 1002` without the new GID, `----i---------e------- /etc/...` from `lsattr`, or an AVC with `tcontext=...user_home_t`. Copy that line exactly.
</details>

<details><summary>Hint 5: proving least privilege</summary>

After the fix, run the original access as the affected user, plus `find PATH -perm -0002` on the paths you touched, plus (for MAC) `getenforce` or `aa-status` showing it is still enforcing. Put all three in the verification section.
</details>
