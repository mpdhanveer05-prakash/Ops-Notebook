# C02-L09 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: counting packages</summary>

`dpkg -l | grep -c '^ii'` counts installed packages on Ubuntu (lines starting `ii`). On Rocky, `rpm -qa | wc -l`. Say which you used; `apt list --installed` also prints a header line.
</details>

<details><summary>Hint 2: listing repositories with their signing</summary>

Ubuntu: `apt-cache policy` (no package name) lists every repository apt uses. Then read the definitions: `grep -rE '^(URIs|Suites|Signed-By)' /etc/apt/sources.list.d/` and `grep -rv '^#' /etc/apt/sources.list`. Legacy keys: `ls /etc/apt/trusted.gpg /etc/apt/trusted.gpg.d/`.
Rocky: `dnf repolist -v` shows each enabled repository's URL; `grep -E '^\[|baseurl|gpgcheck|gpgkey|enabled' /etc/yum.repos.d/*.repo`.
</details>

<details><summary>Hint 3: packages not from the distribution</summary>

Ubuntu: `apt list --installed 2>/dev/null | grep -v -E 'noble|now'` is a rough start; better, for each third-party repository, `apt policy PKG` shows the origin of the installed version, and `apt list --installed | grep ',local\]'` shows packages that no repository offers anymore. Rocky: `dnf list installed | grep -v -E '@(baseos|appstream|extras|anaconda)'` and `dnf list extras` (installed packages that no enabled repository provides).
</details>

<details><summary>Hint 4: security updates</summary>

Ubuntu: `apt list --upgradable 2>/dev/null | grep -- -security`. Rocky: `dnf updateinfo list --security` and `dnf updateinfo summary`.
</details>

<details><summary>Hint 5: when automatic updates last ran</summary>

Ubuntu: `systemctl list-timers 'apt-daily*'` (the LAST column) and `ls -l /var/log/unattended-upgrades/`. Rocky: `systemctl list-timers dnf-automatic.timer` and `journalctl -u dnf-automatic --since -7d`.
</details>
