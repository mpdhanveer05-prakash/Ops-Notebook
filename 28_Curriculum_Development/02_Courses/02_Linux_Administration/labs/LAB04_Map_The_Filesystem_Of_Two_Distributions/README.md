# C02-LAB04 Map the filesystem of two distributions

> Lesson: [C02-L04 The filesystem hierarchy and navigation](../../lessons/L04_The_Filesystem_Hierarchy_And_Navigation.md) · Tier: `local-vm` · Cost: free · About 40 minutes · Status: draft

## Objective

On ubu1 and on rocky1, locate 12 items and record, for each, its **path**, its **type** (as `ls -l` reports it, without following links) and its **owner**. A checker validates each map against the live system. Then write down where the two families differ and why.

## Environment and cost

ubu1 and rocky1 from C02-L02, both running (the checker does not need the network, but you will SSH to both). Free. No `sudo` needed; the lab creates only `~/c02-lab04` on each server.

## Prerequisites

- C02-L04 sections 4.1-4.8 and the commands in section 7.
- The course labs in `~/c02-labs` on both servers (C02-LAB02 step D1).

## Tools and versions

| Tool | ubu1 (Ubuntu 24.04) | rocky1 (Rocky 9) |
|---|---|---|
| `ls`, `stat`, `readlink`, `realpath` | coreutils 9.4 | coreutils 8.32 |
| `findmnt`, `lsblk` | util-linux 2.39 | util-linux 2.37 |
| `find` | findutils 4.9 | findutils 4.8 |
| `tree` | installed in C02-LAB02 | installed in C02-LAB02 |

## What you will build (sketch)

```text
ubu1:~/c02-lab04/                     rocky1:~/c02-lab04/
├── map-ubu1.txt     ← 12 key=PATH|TYPE|OWNER lines       ├── map-rocky1.txt
└── differences.md   ← your comparison table              └── differences.md
```

## Steps

### Step 1: set up on both servers

```bash
# ubu1, then the same on rocky1
cd ~/c02-labs/LAB04_Map_The_Filesystem_Of_Two_Distributions
bash setup.sh
```

```text
copied /home/learner/c02-lab04/map-ubu1.txt
Lab ready. Fill in /home/learner/c02-lab04/map-ubu1.txt, then run: bash check.sh
```

The file name contains the host name, so each server gets its own map.

### Step 2: find the 12 items

Open the map with `less ~/c02-lab04/map-$(hostname -s).txt` to read the questions. Each answer is one line, `key=PATH|TYPE|OWNER`, for example:

```text
temp_dir=/tmp|directory|root
```

- **PATH** is absolute. For items that are links, give the link itself when the question asks for "the file that..." and you found a link; the checker accepts any path that is the right item, and checks the type of *exactly the path you wrote*.
- **TYPE** is one of `regular`, `directory`, `link`, `block`, `character`, `socket`, `pipe`. Read it from the first character of `ls -ld PATH` (lesson section 4.3) or from `stat -c %F PATH`.
- **OWNER** is the user name in the third column of `ls -ld PATH`, or `stat -c %U PATH`.

Use `ls -ld` (with `-d`, so a directory shows itself, not its contents). Useful commands for particular items:

| Item | Try |
|---|---|
| `sshd_config`, `os_release`, `docs_dir` | Lesson sections 4.1 and 7.2; `ls -ld` |
| `system_log` | Lesson section 4.8: the name differs between the families; `ls -l /var/log` |
| `kernel` | `uname -r`, then `ls -l /boot` |
| `self_status` | Lesson section 4.3 and 7.4; whose status is it, and who owns it? |
| `root_device` | `findmnt /` (the SOURCE column); then `ls -l` on that path. On ubu1 the answer is a link; that is fine if you say so |
| `bash_program`, `bin_dir` | `type -a bash`, `readlink -f /bin/bash`, `ls -ld /bin` |
| `null_device` | `ls -l /dev/null` |
| `run_socket` | `find /run -maxdepth 3 -type s 2>/dev/null \| head` (the `2>/dev/null` hides "Permission denied" messages, C02-L05) |

Edit the map with `nano ~/c02-lab04/map-$(hostname -s).txt` (Ctrl+O, Enter saves; Ctrl+X exits).

### Step 3: check each map

```bash
bash check.sh
```

Example on ubu1 with one mistake:

```text
Checking /home/learner/c02-lab04/map-ubu1.txt on ubu1
PASS sshd_config: /etc/ssh/sshd_config | regular | root
PASS system_log: /var/log/syslog | regular | syslog
PASS kernel: /boot/vmlinuz-6.8.0-87-generic | regular | root
PASS self_status: /proc/self/status | regular | learner
FAIL root_device: /dev/mapper/ubuntu--vg-ubuntu--lv is a 'link', not 'block' (ls -ld /dev/mapper/ubuntu--vg-ubuntu--lv)
PASS docs_dir: /usr/share/doc | directory | root
PASS temp_dir: /tmp | directory | root
PASS os_release: /etc/os-release | link | root
PASS bash_program: /usr/bin/bash | regular | root
PASS bin_dir: /bin | link | root
PASS null_device: /dev/null | character | root
PASS run_socket: /run/systemd/journal/stdout | socket | root
RESULT: 1 item(s) wrong
```

The `FAIL` line says exactly what the system reports. Here the mapper name is a symbolic link to `/dev/dm-0`: either write `link`, or write `/dev/dm-0` with type `block`. Fix and re-run until you see `RESULT: all checks passed`. Then do the same on rocky1.

### Step 4: compare the two maps

Show both maps side by side. From your host, for example:

```powershell
ssh learner@192.168.56.11 cat c02-lab04/map-ubu1.txt
ssh learner@192.168.56.12 cat c02-lab04/map-rocky1.txt
```

In `~/c02-lab04/differences.md` on ubu1, fill the table with every item whose path, type or owner differs, and a short "why" for each (family convention, filesystem type, kernel version, installer choice). You should find at least three differences among the 12 items; add the root filesystem type (`findmnt /`) as a fourth.

## Validation

Your lab is complete when:

- [ ] `bash check.sh` ends with `RESULT: all checks passed` on **ubu1** and on **rocky1**.
- [ ] `differences.md` lists at least four differences (three items plus the root filesystem type), each with a reason.
- [ ] You can explain why `self_status` is owned by you, while every other item is owned by `root` or a system account.

`check.sh` reads `map-<hostname>.txt` for the host it runs on and, for each item, checks that the path exists, is the right item, and that your type and owner match `stat` exactly. Items that cannot exist on a machine (no kernel in `/boot` inside a container, for example) print `SKIP`. It exits 1 if anything fails.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL ... not found: run setup.sh on this host first` | Map created on the other server, or the host name differs | Run `setup.sh` on this server; the file name is `map-$(hostname -s).txt` |
| `FAIL key: no answer` | The `?` is still there, or the key name was changed | Keep the key exactly as in the template |
| `FAIL key: ... is a 'link', not 'regular'` | You described the target, but wrote the link's path | Describe the path you wrote, or write the target's path instead (`readlink -f`) |
| `FAIL kernel: ... is not the running kernel` | A different installed kernel was chosen | Use the file whose name ends in exactly `uname -r` |
| `FAIL system_log: /var/log/syslog does not exist on rocky1` | Family difference | Rocky uses `/var/log/messages` |
| `FAIL self_status ... owned by 'root'` | You ran `check.sh` with `sudo` | Run it as `learner`: `/proc/self` is whoever reads it |
| `stat: cannot statx ...: Permission denied` | A path inside a directory you may not search | Choose a different socket or path that `learner` can reach |

## Cleanup

Keep your maps if you want them (copy them to the host with `scp`), then on each server:

```bash
bash cleanup.sh
bash check.sh --cleaned
```

```text
removed /home/learner/c02-lab04
PASS /home/learner/c02-lab04 removed
```

## Stretch goals

- Add three items of your own to the map: the authentication log, the package database directory and the network configuration directory for each family (lesson section 4.8). The checker ignores extra keys, so verify them yourself with `ls -ld`.
- Find the largest directory under `/var` on each server with `sudo du -xh --max-depth=1 /var | sort -h | tail -n 4`. Why does `-x` matter?
- Run `ls -l /proc/$$/cwd /proc/$$/exe` and explain both links.
- Read `man 7 hier` on each server and find one directory it describes that does not exist on your system.
