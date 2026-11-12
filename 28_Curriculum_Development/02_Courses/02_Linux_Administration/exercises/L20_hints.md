# C02-L20 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: getting an unseen fault without a study partner</summary>

Use Part A of C02-LAB20. Run `bash setup.sh`, then, without reading what you are doing too closely, ask someone else to pick one of these and apply it, or pick one at random with `shuf -n1` from a list you write first: stop the practice server (`sudo systemctl stop lab20-sshd`); remove the client's key from `authorized_keys`; add `DenyUsers lab20ops` to the drop-in and restart; change `ListenAddress` to another port; change the hosts line. Each gives a different client message. Better still, ask a classmate to change something on rocky1 and give you only the ticket.
</details>

<details><summary>Hint 2: structuring the message table</summary>

Columns that work: *Client message (last line)* · *Layer* · *What it proves* · *Confirm with (command)* · *Usual fix*. Copy the wording of each message from your own terminal during the lab rather than from memory: the runbook will be searched for exact text.
</details>

<details><summary>Hint 3: Ubuntu and Rocky differences to include</summary>

Unit names (`ssh` vs `sshd`), log files (`/var/log/auth.log` vs `/var/log/secure`), the socket on Ubuntu (`ssh.socket`), firewall tools (`ufw status verbose` vs `firewall-cmd --list-all`), the firewall's default for unmatched traffic (drop vs reject), and SELinux labels on Rocky (`ls -Z`, `restorecon`).
</details>

<details><summary>Hint 4: the console section</summary>

Write down the click path for your hypervisor (for example "VirtualBox Manager → select rocky1 → Show"), which account to use, and where its password is stored ("Bitwarden item 'lab console asha'"). Test it now: log in on each VM's console once. A console section that has never been tried is a guess.
</details>

<details><summary>Hint 5: prevention steps that are specific</summary>

"Be careful with sshd" is not a step. Good steps name a check and a moment: "Before reloading sshd: `sudo sshd -t` must print nothing", "After any change under /home: run `ssh -o BatchMode=yes <host> true` for one user", "When a server's address changes: update the shared hosts block and run `getent hosts` on both VMs".
</details>
