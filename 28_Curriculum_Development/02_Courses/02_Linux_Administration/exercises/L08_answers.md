# C02-L08 Knowledge check: answers

1. **b) `Operation not permitted` for root.** Root bypasses mode and ACL checks for reading and writing, so a refusal for root points at something modes cannot explain: the immutable or append-only attribute (`lsattr`), or (with `Read-only file system`) a read-only mount. (a) is the ordinary mode/ACL/MAC case, (c) is a missing path, and (d) is an application's translation of some refusal, cause unknown.

2. **`/srv/brewbase` blocks her.** `namei` reports a problem on the first component it cannot reach (`menu`), so the directory above it, `brewbase` (`drwx------ root root`), gives others no search permission. If all users should read the menu, the least-privilege fix is `sudo chmod o+x /srv/brewbase` (traverse without listing), or `755` only if listing the directory is also a requirement. Then test as Asha: `sudo runuser -u asha -- cat /srv/brewbase/menu/today.txt`.

3. **`id ravi` reads `/etc/group`; the job's process kept the group list it got when it started**, before Ravi was added. The kernel checks the process's credentials, not the file. Proof: the `Groups:` line of `/proc/PID/status` for the job's PID does not contain the GID of `reports` (`getent group reports` shows the GID). Fixes (any two): log out completely and back in, then restart the job; start it from a shell opened with `newgrp reports`; if the job is a systemd service, `systemctl restart` it (systemd recomputes groups at every start).

4. **Evidence:** `ls -Z /usr/share/nginx/html/menu` (shows `user_home_t` or similar, kept by `mv`); `sudo ausearch -m AVC -ts recent` (an AVC with `comm="nginx"`, `scontext=...httpd_t`, `tcontext=...user_home_t`, `permissive=0`); `sudo tail /var/log/nginx/error.log` (the `(13: Permission denied)` line with the path). Optionally `getenforce` to confirm Enforcing. **Fix:** `sudo restorecon -Rv /usr/share/nginx/html/menu`, because that path already has a default rule giving `httpd_sys_content_t`.

5. **Permissive mode logs denials without enforcing them**, so if the access works with `setenforce 0` and fails with `setenforce 1` you have proved SELinux is the cause; that is useful for a minute on one host. As a fix it removes the protection for every confined service on the machine (a compromised web server could then read anything its Unix user can), and it does not survive a reboot unless someone also edits `/etc/selinux/config`, which makes it worse. Fix the actual mismatch instead: the file's label (`restorecon`, `semanage fcontext`), a boolean (`setsebool -P`) or a port type (`semanage port -a`).

6. **Commands:**
   ```bash
   sudo chown brewbase:brewbase /var/log/brewbase
   sudo chmod 750 /var/log/brewbase
   sudo systemctl restart SERVICE
   sudo runuser -u brewbase -- test -w /var/log/brewbase && echo writable
   sudo journalctl -u SERVICE -n 5 --no-pager
   ls -l /var/log/brewbase/
   ```
   The service account becomes the owner of only its log directory; group and others get nothing they did not have before (no world write). Verification is as `brewbase`, then by restarting the service and seeing `app.log` written. Alternatives that are equally good: `LogsDirectory=brewbase` in the unit (C02-L11), or group ownership `root:brewbase` with `2770` if root-owned is a policy.

7. **Ubuntu:** `sudo journalctl -u ssh` (or `/var/log/auth.log`); **Rocky:** `sudo journalctl -u sshd` (or `/var/log/secure`). The line is `Authentication refused: bad ownership or modes for directory /home/meera`. With `StrictModes yes`, sshd refuses keys when the home directory, `~/.ssh` or `authorized_keys` is writable by group or others. **Fix:** `sudo chmod 755 /home/meera` (or `750`/`700` by policy; any mode without group/other write), keep `~/.ssh` at `700` and `authorized_keys` at `600`, owned by `meera`.

8. **SELinux** labels every process and file with a type and allows an access only if the policy has a rule for that process type and that file type (path-independent: the label travels with the file); denials are AVC records in `/var/log/audit/audit.log`. **AppArmor** attaches a profile to selected programs listing the paths they may use, so it is path-based and programs without a profile are unconfined; denials appear in the kernel log (`journalctl -k`, `apparmor="DENIED"`), or the audit log if `auditd` is installed.

9. **Check the mount options:** `findmnt -T /mnt/data/tools` (look for `noexec`). Running through `bash` works because bash only reads the file, which is exactly what `noexec` allows. The right fix is to install the tool where programs belong (`/usr/local/bin`, `/opt/...`) rather than removing `noexec` from a data volume. Also confirm the user has `r` and `x` on the file and every directory (`namei -l`), and that the shebang and line endings are correct (C01-L09).
