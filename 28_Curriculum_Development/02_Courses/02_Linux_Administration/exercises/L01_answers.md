# C02-L01 Knowledge check: answers

1. **b) the process scheduler.** Scheduling is a core kernel job (C01-L03). `apt`, Bash and the installer are user-space programs that a distribution chooses and packages.

2. **c) `dnf`.** `ID_LIKE` lists the families a system is compatible with; `rhel` means the Red Hat family, whose package manager is `dnf` (`yum` still exists as another name for it on RHEL 8 and 9). `zypper` is SUSE's and `apk` is Alpine's.

3. **Model answer.** CentOS Linux was a free rebuild of RHEL; it is retired (Linux 8 ended in December 2021, Linux 7 on 30 June 2024). CentOS Stream still exists but is RHEL's development branch: changes appear there *before* they reach RHEL, so it moves continuously. Rocky Linux is a free, community-built distribution compatible with RHEL that took over CentOS Linux's old role for production servers.

4. **Red Hat family, Enterprise Linux 9.8 (for example Rocky Linux or RHEL 9.8), on x86-64.** `el9_8` means Enterprise Linux 9, minor release 8; `x86_64` is the 64-bit Intel/AMD architecture. You cannot tell Rocky from RHEL or AlmaLinux from the kernel string alone; `/etc/os-release` would say.

5. **Model reply.** "For a production database I recommend Ubuntu 24.04 LTS rather than 25.10. 25.10 is an interim release supported for only nine months, so we would have to rebuild the server within a year. 24.04 LTS receives free security updates until May 2029 (and to 2034 with Ubuntu Pro), keeps the same software versions for its whole life, and is what our other servers and tools are tested on. If we need a newer database version, we can install it from the database vendor's repository on 24.04." Also accepted: Ubuntu 26.04 LTS (standard support to May 2031) with a reason, as long as an LTS release is chosen and the date is given.

6. Enterprise vendors **back-port** fixes: Red Hat keeps the 5.14 base for the whole life of RHEL 9 but applies security fixes and new drivers to it continuously, so an updated 2026 RHEL-family kernel contains fixes for vulnerabilities discovered long after 5.14 was first released. A laptop kernel that has not been updated for a year lacks a year of fixes, whatever its upstream number. The patch level depends on updates applied, not on the first three numbers.

7. Any two of: **`amazon-linux-extras`** exists only on Amazon Linux 2, which reached end of support on 30 June 2026 (use `dnf install nginx` on Amazon Linux 2023); **`service nginx start`** is pre-systemd style (use `sudo systemctl enable --now nginx`); the package name `nginx1` is an AL2 "extras" topic name, not a normal package name.

8. **c) Ubuntu 24.04 LTS** (standard support until May 2029). Ubuntu 20.04's standard support ended on 31 May 2025 (paid Ubuntu Pro only), CentOS Linux 7 reached end of life on 30 June 2024 and Amazon Linux 2 on 30 June 2026.

9. Any three: a graphical desktop wastes RAM and CPU the applications need; fewer packages means a smaller attack surface and fewer updates; nobody sits at a server's screen, so administration is remote; automation works with text commands and files, not graphical tools.

## Section 8 lab: model answers for step 4

| Line | Where it comes from | Current equivalent |
|---|---|---|
| (a) `yum install -y httpd && chkconfig httpd on` | CentOS/RHEL 6 era (`chkconfig` predates systemd) | Rocky 9: `sudo dnf install -y httpd && sudo systemctl enable --now httpd`. Ubuntu 24.04: `sudo apt install -y apache2` (enabled automatically) |
| (b) `sudo apt-key add repo.gpg` | Debian/Ubuntu before about 2022 (`apt-key` is deprecated) | Store the key in `/etc/apt/keyrings/` and reference it with `signed-by` in the repository definition (C02-L09) |
| (c) `ifconfig eth0` | Any family, `net-tools` era; `eth0` naming also suggests an older system | `ip address show` (and the interface's real name, such as `enp0s3`) (C02-L18) |
| (d) `sudo amazon-linux-extras install nginx1` | Amazon Linux 2, end of support 30 June 2026 | `sudo dnf install -y nginx` on Amazon Linux 2023 |
| (e) `deb http://archive.ubuntu.com/ubuntu focal main` | Ubuntu 20.04 (`focal`), out of standard support since 31 May 2025 | 24.04 uses `noble`, and its default sources live in the deb822 file `/etc/apt/sources.list.d/ubuntu.sources` (C02-L09) |

**Step 5 (example).** "For a new production server today I would choose Ubuntu 24.04 LTS (standard support until May 2029, checked on ubuntu.com/about/release-cycle on 12 November 2026), because it is supported for years, matches our tooling and is the default image in our cloud; if the software vendor certifies only RHEL, Rocky Linux 9 (security support until 31 May 2032)."
