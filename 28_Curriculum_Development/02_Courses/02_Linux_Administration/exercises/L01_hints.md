# C02-L01 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: where to find the dates</summary>

Use only the vendors' own pages: Canonical's release cycle page (`ubuntu.com/about/release-cycle`), the Rocky Linux releases page (`docs.rockylinux.org/releases/`), AlmaLinux's release page, or Red Hat's RHEL life cycle page. Write the URL and today's date next to every date you copy. Canonical gives months; say which day you assumed.
</details>

<details><summary>Hint 2: "current point or minor release"</summary>

For Ubuntu, look in the release folder (`releases.ubuntu.com/24.04/`) for the highest `24.04.x` server ISO. For Rocky Linux, the releases page has a "latest minor version" column. A running server tells you too: `PRETTY_NAME` in `/etc/os-release`.
</details>

<details><summary>Hint 3: the replacement rule</summary>

Think about how long a migration really takes (testing, change windows, the application team's time). A rule such as "plan the replacement 18 months before end of standard support, finish 6 months before" gives a safety margin. Say what happens to servers that miss it (for example, Ubuntu Pro as a temporary bridge, with a named owner).
</details>

<details><summary>Hint 4: the "do not use" list</summary>

Section 4.6 names four retirements with dates. Also consider whole categories: interim Ubuntu releases (nine months of support) and rolling distributions for servers.
</details>

<details><summary>Hint 5: translating the runbook</summary>

On Ubuntu the Apache web server package is `apache2`, and Debian-family packages that contain a service usually enable and start it when installed. `yum update` becomes two `apt` steps. For `chkconfig`, `service` and `ifconfig`, section 4.7's table gives the modern tool and the lesson that teaches it.
</details>

<details><summary>Hint 6: the manager paragraph</summary>

Compare an LTS release with a car model that the manufacturer promises to service for five to ten years, then give the accurate version: security fixes for a published period, few disruptive changes, a known end date to plan for. Keep it to four or five sentences.
</details>
