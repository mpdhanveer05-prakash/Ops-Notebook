# C02-L09 Knowledge check: answers

1. **b) `/etc/apt/sources.list.d/ubuntu.sources`.** Ubuntu 24.04 moved its own repositories to a deb822 file; `/etc/apt/sources.list` keeps only a comment pointing there (a is the pre-24.04 location). (c) is the RHEL-family location, and (d) holds the downloaded indexes, not the definitions.

2. **`apt-key add` put every key into one global keyring that apt trusted for every repository**, so any vendor's key (or a stolen one) could sign packages that replace packages from Ubuntu's own repositories. The replacement has two parts: (1) store each vendor's key as its own file in `/etc/apt/keyrings/` (readable by all, owned by root); (2) bind it to that repository only with `Signed-By:` in a `.sources` file (or `[signed-by=...]` in a one-line entry). Ubuntu 24.04 still has `apt-key` but warns; Debian 13 dropped it.

3. **Ubuntu:** `dpkg -S /usr/bin/curl` → `curl: /usr/bin/curl`. **Rocky:** `rpm -qf /usr/bin/curl` → `curl-...el9...` (on minimal installs it may be `curl-minimal`). **Missing command on Rocky:** `dnf provides semanage` (→ `policycoreutils-python-utils`), which searches repositories, not only installed packages.

4. **`apt upgrade`** upgrades installed packages and may install new dependencies but never removes a package; **`apt full-upgrade`** may also remove packages when that is needed to complete upgrades with changed dependencies (read its plan carefully). **`apt remove`** deletes the package's files but keeps its configuration files (status `rc` in `dpkg -l`), so reinstalling restores your settings; **`apt purge`** also deletes the configuration files.

5. **The legacy Kubernetes repository was frozen in September 2023 and removed in March 2024 (DEP-45)**, so the address no longer serves a repository. Remove the old definition (and its key from any legacy keyring) and add the community repository `https://pkgs.k8s.io/core:/stable:/v1.XX/deb/` for a supported minor version, with its `Release.key` in `/etc/apt/keyrings/` and `Signed-By` in a `.sources` file. Then `sudo apt update` and check `apt policy kubectl`.

6. **Commands:**
   ```bash
   dnf history                         # find the transaction ID of yesterday's upgrade
   dnf history info 42                 # confirm what it changed (42 is an example ID)
   sudo dnf history undo 42 -y         # reverse it (downgrades the packages it upgraded)
   sudo dnf install -y python3-dnf-plugin-versionlock
   sudo dnf versionlock add TOOLPKG    # lock at the restored version
   dnf versionlock list
   ```
   Record why the lock exists and when it will be removed (`sudo dnf versionlock delete TOOLPKG`). The undo works only if the older version is still in a repository or the cache.

7. **Not necessarily.** Ubuntu keeps the upstream version it released with (1.24.0) for the life of the release and **backports** security fixes into it; the fixes appear as new package revisions (`ubuntu7.1`, `ubuntu7.2`...). Installed equals candidate, so the server has the newest fixes Ubuntu has published for that package, provided `apt update` ran recently. Check advisories (Ubuntu Security Notices) or the package changelog (`apt changelog nginx`) rather than comparing with upstream.

8. **Ubuntu:** install the required version from the per-minor pkgs.k8s.io stream and `sudo apt-mark hold kubectl`. **Rocky:** install the version from the matching stream, then `sudo dnf versionlock add kubectl`. The per-minor repository already stops jumps to a new minor; the hold/lock also stops patch updates. **Risk:** held packages miss security fixes, including through automatic updates, so document an owner and review date and lift the hold during each cluster upgrade.

9. **Ubuntu:** `/etc/apt/apt.conf.d/20auto-upgrades` with `APT::Periodic::Update-Package-Lists "1";` and `APT::Periodic::Unattended-Upgrade "1";` (which origins are installed is set in `50unattended-upgrades`, by default the security pocket). **Rocky:** in `/etc/dnf/automatic.conf`, `upgrade_type = security` and `apply_updates = yes`, then `sudo systemctl enable --now dnf-automatic.timer`.

10. **The two families have different policies for packaged services**: Debian/Ubuntu maintainer scripts usually enable and start a service at install time, while RHEL-family packages leave it disabled and stopped. An automation script that "installs nginx" therefore leaves different states. It must state the desired state explicitly on both (`systemctl enable --now nginx`, or disable it if it should not run) and verify with `systemctl is-active` and `is-enabled`. Configuration management tools (C14) make this explicit for the same reason.
