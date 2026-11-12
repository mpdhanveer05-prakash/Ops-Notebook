# C02-L24 Practical assignment: reference solution

Open only after you have a complete answer of your own. This is one good answer; yours may be organised differently.

## account-report.sh

Checked with `bash -n` and ShellCheck (no findings), and run against test account data in the formats of `getent passwd`, `getent group` and `id` (outputs below come from that test run; on ubu1 your accounts will differ).

```bash
#!/usr/bin/env bash
# account-report.sh - read-only report of human accounts (UID >= 1000) and who has admin rights.
# Usage:   ./account-report.sh         (sudo ./account-report.sh also shows password ages)
# Exit status: 0 = only allowed admins, 1 = unexpected admin accounts found, 2 = usage error
set -u

allowed_admins="asha"             # space-separated list of accounts that may be in sudo/wheel

if [[ $# -ne 0 ]]; then
  echo "usage: $0   (no arguments)" >&2
  exit 2
fi

# The admin group is sudo on Ubuntu and wheel on Rocky; use whichever exists.
admin_group=sudo
if ! getent group sudo >/dev/null; then
  admin_group=wheel
fi

unexpected=""
printf '%-12s %-20s %-10s %-24s %-14s %-6s %s\n' USER "FULL NAME" PRIMARY GROUPS SHELL ADMIN MAXDAYS

while IFS=: read -r user _ uid gid gecos _ shell; do
  if [[ $uid -lt 1000 || $uid -eq 65534 ]]; then
    continue
  fi
  primary=$(getent group "$gid" | cut -d: -f1)
  groups=$(id -nG "$user" | tr ' ' ',')
  admin=no
  if [[ ,$groups, == *,"$admin_group",* ]]; then
    admin=yes
    if [[ " $allowed_admins " != *" $user "* ]]; then
      unexpected="$unexpected $user"
    fi
  fi
  maxdays=n/a
  if [[ $EUID -eq 0 ]]; then
    maxdays=$(getent shadow "$user" | cut -d: -f5)
  fi
  printf '%-12s %-20s %-10s %-24s %-14s %-6s %s\n' "$user" "${gecos%%,*}" "$primary" "$groups" "$shell" "$admin" "${maxdays:-none}"
done < <(getent passwd)

if [[ $EUID -ne 0 ]]; then
  echo "note: run with sudo to see password ages (MAXDAYS)"
fi
if [[ -n $unexpected ]]; then
  echo "FINDING: unexpected members of $admin_group:$unexpected" >&2
  exit 1
fi
echo "OK: only allowed accounts ($allowed_admins) are in $admin_group"
exit 0
```

## Example run (ubu1, not root, with a test admin `ravi` added)

```text
USER         FULL NAME            PRIMARY    GROUPS                   SHELL          ADMIN  MAXDAYS
asha         Asha Rao             asha       asha,sudo,ops            /bin/bash      yes    n/a
ravi         Ravi Kumar           ravi       ravi,ops,sudo            /bin/bash      yes    n/a
note: run with sudo to see password ages (MAXDAYS)
FINDING: unexpected members of sudo: ravi
exit 1
```

After `sudo gpasswd -d ravi sudo`, the last lines become `OK: only allowed accounts (asha) are in sudo` and the exit status 0.

## Design notes

- **Read-only by construction:** the only commands are `getent`, `id`, `cut`, `tr` and `printf`; nothing writes to the system.
- `while IFS=: read -r user _ uid gid gecos _ shell` names the seven `passwd` fields; `_` is a conventional name for fields you ignore.
- `done < <(getent passwd)` (process substitution) feeds the loop without a pipe, so the `unexpected` variable set inside the loop is still visible after it. With `getent passwd | while ...`, the loop would run in a subshell and the variable would be lost: a classic Bash surprise covered in C06-L04.
- `${gecos%%,*}` keeps the full name and drops the extra GECOS fields Ubuntu's `adduser` adds (`Asha Rao,,,`).
- The admin group is detected (`sudo` on Ubuntu, `wheel` on Rocky), so the same script works on both VMs.
- Membership tests wrap lists in separators (`,$groups,` and `" $allowed_admins "`) so `ops` does not match `devops`.

## Marking notes

- It must not modify anything; any `useradd`, `usermod`, `chage -M` or write into `/etc` fails the assignment.
- Exit statuses 0, 1 and 2 must behave as specified; ShellCheck must be clean.
- Accept other layouts (CSV output, separate sections) as long as every required field is present.
