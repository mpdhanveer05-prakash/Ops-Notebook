# C02-L04 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: the program file</summary>

The SSH server program is called `sshd`. `type -a sshd` or `command -v sshd` may say nothing for an ordinary user because it lives in a directory for administrative programs; try `ls -l /usr/sbin/sshd` and `readlink -f`. To find the package: `dpkg -S /usr/sbin/sshd` on Ubuntu, `rpm -qf /usr/sbin/sshd` on Rocky.
</details>

<details><summary>Hint 2: configuration and drop-ins</summary>

Lesson section 7.2 listed `/etc/ssh`. A drop-in directory has the same name as the main file plus `.d`. Use `ls -ld` so that directories show themselves.
</details>

<details><summary>Hint 3: host keys</summary>

Each host key comes as a pair: the private key file and the `.pub` public key. Compare the permission strings of the two with `ls -l /etc/ssh/ssh_host_*`. Who can read each? (On Rocky, also look at the group column.)
</details>

<details><summary>Hint 4: log files</summary>

Lesson section 4.8 names each family's authentication log. Confirm by logging in over SSH again and looking at the last lines: `sudo tail -n 5 <file>`.
</details>

<details><summary>Hint 5: runtime files</summary>

`ls /run` while the service runs. On Ubuntu 24.04, look for a directory with `sshd` in its name; on Rocky, a `.pid` file. `find /run -maxdepth 2 -name '*ssh*' 2>/dev/null` finds both.
</details>

<details><summary>Hint 6: which filesystem</summary>

`findmnt -T /etc/ssh` and `findmnt -T /run/<what you found>`. One is a disk filesystem (with a `/dev/...` source); the other is in RAM.
</details>
