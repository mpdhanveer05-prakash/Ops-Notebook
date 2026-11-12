# C02-L25 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: structure of inventory.sh</summary>

Write a small function that prints a Markdown heading, the command line and the command's output inside a fenced code block, then call it once per row of lesson section 4.5. Redirect the whole group (`{ ...; } > "$out"`) into a file named with `$(hostname)` and `$(date +%F)`. Capture errors (`2>&1`) so a missing tool shows up in the report instead of stopping it.
</details>

<details><summary>Hint 2: commands that differ between the VMs</summary>

Pending reboot: `dnf needs-restarting -r` on Rocky, `/var/run/reboot-required` on Ubuntu; test `command -v dnf` to choose. Time service: chronyd on Rocky, systemd-timesyncd on Ubuntu 24.04 (`timedatectl timesync-status`). Admin group: `wheel` vs `sudo`.
</details>

<details><summary>Hint 3: writing Checks that someone else can follow</summary>

Each check is one numbered line: the exact command, then "healthy:" and the expected output. Run every command while writing it. If a check needs sudo, say so. If "healthy" depends on a number (disk below 80%), state the number.
</details>

<details><summary>Hint 4: the P01 mapping</summary>

Use the table in lesson section 4.8 as the left column of your README table. For each row, link the files that prove you did it (scripts, unit files, check outputs, incident notes). Where you have nothing yet, write "missing" and what you will add; an honest gap list is part of the assignment.
</details>
