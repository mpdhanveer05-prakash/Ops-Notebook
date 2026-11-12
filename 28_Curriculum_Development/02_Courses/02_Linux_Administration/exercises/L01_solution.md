# C02-L01 Practical assignment: reference solution

Open only after you have a complete answer of your own. Dates were checked on 12 November 2026 on the vendors' pages named below; check them again on the day you do the assignment.

## Brewbase server operating system policy (draft)

**1. Approved releases for new servers**

| Family | Release | Current point/minor | Standard / active support ends | Security-only support ends | Source (checked 2026-11-12) |
|---|---|---|---|---|---|
| Debian | Ubuntu Server 24.04 LTS | 24.04.5 | May 2029 (we plan with 31 May 2029) | May 2034 with Ubuntu Pro (ESM) | https://ubuntu.com/about/release-cycle |
| Red Hat | Rocky Linux 9 | 9.8 (28 May 2026) | 31 May 2027 (active support) | 31 May 2032 | https://docs.rockylinux.org/releases/ |

Ubuntu 26.04 LTS (standard support to May 2031) and Rocky Linux 10 (to 31 May 2035) are acceptable alternatives once our tooling is tested on them; until then, new servers use the releases above so that they match our scripts and documentation.

**2. Replacement rule.** Every server's support end date is recorded in the inventory at build time. Replacement planning starts 18 months before the end of *standard* support (Ubuntu) or of security support (Rocky); replacement is finished 6 months before. A server that misses the deadline needs a named owner and an approved exception, and for Ubuntu must be enrolled in Ubuntu Pro (ESM) until it is replaced.

**3. Do not use**

| Release | Reason |
|---|---|
| CentOS Linux 7 | End of life 30 June 2024 |
| CentOS Linux 8 / CentOS Stream 8 | Ended 31 December 2021 / 31 May 2024 |
| Ubuntu 20.04 LTS | Standard support ended 31 May 2025 |
| Amazon Linux 2 | End of support 30 June 2026; use Amazon Linux 2023 |
| Any Ubuntu interim release (for example 25.10) | Supported for only nine months |
| Rolling distributions (Arch, openSUSE Tumbleweed) and CentOS Stream for production | No stable release to keep consistent |

**4. Legacy runbook translated for Ubuntu 24.04**

| Legacy line | Ubuntu 24.04 equivalent |
|---|---|
| `yum update -y` | `sudo apt update && sudo apt upgrade -y` (C02-L02, deeper in C02-L09) |
| `yum install -y httpd` | `sudo apt install -y apache2` |
| `chkconfig httpd on` | `sudo systemctl enable apache2` (C02-L11); Ubuntu already enables it at install |
| `service httpd start` | `sudo systemctl start apache2` (C02-L11) |
| `ifconfig eth0` | `ip address show` (C02-L18); the interface is likely named `enp0s3` or similar, not `eth0` |

**5. For managers.** For a server, the newest version is not the best choice; the best choice is the one that will receive security fixes for longest without changing underneath us. "Long-term support" releases get those fixes for five years or more and keep the same software versions throughout, so the systems we build today behave the same until we deliberately replace them. Newer, short-lived versions add features but stop receiving fixes within months, which would force us to rebuild servers far more often. We therefore use long-term releases and plan their replacement well before the published end date.

## Marking notes

- Dates must match the vendor page on the day of marking; accept later point/minor releases (24.04.6, 9.9) if they exist by then.
- Accept Ubuntu 26.04 LTS or Rocky/AlmaLinux 10 as the approved releases if justified, and AlmaLinux 9 instead of Rocky 9 (support to 31 May 2032).
- Reject any interim, rolling or end-of-life recommendation, and any date without a source.
- The runbook must use `apache2`, not `httpd`; `systemctl` and `ip` lines may cite the later lessons rather than give full commands.
- Common error: giving Rocky 9's end of *active* support (31 May 2027) as its end of life. Both dates should appear, labelled.
