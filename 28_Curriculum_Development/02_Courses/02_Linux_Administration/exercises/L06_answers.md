# C02-L06 Knowledge check: answers

1. **b) `/etc/shadow`.** It is readable only by root. `/etc/passwd` is world-readable and holds `x` in the password field; `/etc/group` lists groups; `/etc/sudoers` is the sudo policy.

2. User name `ravi`; `x` = hash in `/etc/shadow`; UID 1002 (a person); primary GID 1002 (his private group); comment "Ravi Menon"; home `/home/ravi`; login shell `/bin/bash`.

3. The `!` before the hash means the password is **locked** (password logins fail, though the old hash is kept for unlocking). Field 3 is `0`, so he will also be **forced to change the password** at the next login once unlocked. (`$y$` shows it was hashed with yescrypt, so this is an Ubuntu system.)

4. **b) only her primary group and `dev`.** `-G` without `-a` replaces the whole supplementary list; her primary group (in `/etc/passwd`) is not affected. Restore with `usermod -aG ops,adm asha`.

5. Rule (file `/etc/sudoers.d/support-journal`):
   `%support ALL=(root) /usr/bin/journalctl -u brewbase-web.service`
   Validate with `sudo visudo -cf /tmp/support-journal` before `sudo install -o root -g root -m 0440 /tmp/support-journal /etc/sudoers.d/support-journal`, then `sudo visudo -c`. (Because arguments must match exactly, users must type that exact command; listing extra forms, such as with `-n 100`, is a design choice. Note that `journalctl` opens a pager, and a pager can start a shell, so add `--no-pager` to the allowed command or set `Defaults!/usr/bin/journalctl env_reset` and `SYSTEMD_PAGER` carefully: C02-L12 discusses this.)

6. In sudoers, `*` in arguments matches any characters **including spaces**, so the rule also matches `systemctl restart brewbase-x ssh.service` or `systemctl restart brewbase-web.service sshd.service`: any service can be restarted. List the exact commands instead.

7. `passwd -l` locks only the **password**; SSH key authentication does not use the password, so a key in `~/.ssh/authorized_keys` still works. Expire the account (`sudo usermod -e 1 user` or `chage -E 0`), which blocks every login through PAM, end the sessions (`pkill -u user`), remove or archive the keys, and then remove the account with `userdel -r` as offboarding requires. Investigate the login (`last`, auth log).

8. Any three: system UID below 1000 (`--system`); no login shell (`--shell /usr/sbin/nologin`); no usable password (the default for `--system`); a system home holding its data or none (`--home-dir /var/lib/app --create-home`, or `--no-create-home`); a descriptive comment (`--comment`); no admin groups (do not pass `-G sudo`/`wheel`).

9. Rocky: `sudo usermod -aG wheel name`. Ubuntu: `sudo usermod -aG sudo name`. In both cases the user must log in again, and it should be granted only to people who administer the whole server.

10. `sudo lastlog` (or `lastlog -u 1000-60000` for human accounts) and look for **"Never logged in"**; compare with the HR or team list, and check `last` for recent activity. Unused accounts should be locked and removed.
