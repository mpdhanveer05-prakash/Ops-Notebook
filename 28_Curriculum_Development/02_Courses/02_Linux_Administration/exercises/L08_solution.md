# C02-L08 Practical assignment: reference solution

Open only after you have a complete answer of your own.

## Example runbook (condensed)

```markdown
# Runbook: "Permission denied" / "Operation not permitted"

Before you start: copy the exact error, the time, and who/what was refused. Change nothing yet.

1. Identity - who is asking?
   Run (both): id USER; ps -o pid,user,group,supgrp,cmd -p PID; grep -E '^(Uid|Gid|Groups)' /proc/PID/status
               systemctl show SERVICE -p User -p Group -p SupplementaryGroups
   Look for:   wrong user; a group in `id USER` but missing from /proc/PID/status (stale session)
   Fix:        correct User=/Group=; re-login / newgrp / restart the service

2. Traversal - can it pass every directory?
   Run (both): sudo runuser -u USER -- namei -l /full/path     (and sudo namei -l /full/path)
   Look for:   a directory without x for the class that applies (e.g. drwx------ root root brewbase)
   Fix:        chmod o+x or g+x on that directory only

3. Mode and owner of the target
   Run (both): stat -c '%A %U:%G %n' PATH
   Look for:   owner bits applying to the owner; wrong owner after copy/restore
   Fix:        chown/chgrp to the intended owner; chmod the one missing bit

4. ACL
   Run (both): getfacl -p PATH   (any + in ls -l)
   Look for:   #effective lower than the entry (mask); entry missing on the file but present as default
   Fix:        setfacl -m ... (recalculates mask); add default entries for future files

5. Mounts and attributes
   Run (both): findmnt -T PATH; lsattr PATH; journalctl -k | tail   (for remount-ro)
   Look for:   ro / noexec in OPTIONS; i or a in lsattr
   Fix:        run programs from a proper location; chattr -i after asking who set it;
               never remount rw after I/O errors without checking the disk

6. MAC
   Rocky:  getenforce; ls -Z PATH; sudo ausearch -m AVC -ts recent
   Ubuntu: sudo aa-status; sudo journalctl -k -g 'apparmor="DENIED"'
   Look for: AVC with comm, tcontext, permissive=0 / apparmor="DENIED" with profile and name
   Fix:    restorecon -Rv (semanage fcontext -a first for new paths); setsebool -P;
           AppArmor: rule in /etc/apparmor.d/local/<profile>, apparmor_parser -r

7. Verify and close
   sudo runuser -u USER -- <original access>; find TOUCHED_PATHS -perm -0002; getenforce / aa-status
   Write the incident note.

Never: chmod 777 or o+w; setenforce 0 / SELINUX=disabled as a fix; disable AppArmor;
       run the service as root; add the user to sudo/wheel/adm to fix file access;
       remove noexec from /tmp; remove +i without finding out why it was set.
```

## Example incident note (for a stale group membership)

> **Symptom:** 09:10 Ravi reports his report job shows `Permission denied` reading `/srv/brewbase-reports/daily.csv`, although he was added to `reports` on Friday.
> **Evidence:** `getent group reports` → `reports:x:1006:ravi`. Job PID 2311: `grep Groups /proc/2311/status` → `Groups: 1002` (no 1006). `stat` of the file: `-rw-r----- root:reports`. `namei -l` as ravi from a fresh `runuser` passes every directory.
> **Cause:** the job was started before the group change, so its process never received group 1006.
> **Fix:** restarted the job from a fresh login (`systemctl restart` of its unit). No permissions changed.
> **Verification:** new PID 2398 has `Groups: 1002 1006`; the job log shows `OK`; `sudo runuser -u ravi -- head -n1 /srv/brewbase-reports/daily.csv` works; `find /srv/brewbase-reports -perm -0002` prints nothing.
> **Prevention:** onboarding checklist now says "log out of all sessions and restart personal jobs after a group change"; the job will move to a systemd service with `SupplementaryGroups=reports`.

## Marking notes

- Accept any order that starts with identity and ends with verification; accept the kernel's order (mounts before modes) too.
- Each question must have at least one runnable command; MAC must have both distributions.
- Reject runbooks whose fixes include `setenforce 0` without "diagnosis only, switch back", or any 777.
- The incident note must quote the decisive evidence line, and verification must be as the affected identity.
