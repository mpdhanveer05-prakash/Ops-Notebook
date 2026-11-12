# C06-L22 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: install-units</summary>

The units must call the installed paths (`/usr/local/bin/...`). Install them with `install -m 644 systemd/*.service systemd/*.timer /etc/systemd/system/`, then `systemctl daemon-reload` and `systemctl enable --now` **the timers only**. Make the target refuse to run unless `PREFIX=/usr/local` and the user is root.
</details>

<details><summary>Hint 2: proving uninstall</summary>

Before `make install`, `find "$PREFIX" -newer /tmp/marker` lists nothing; after `make uninstall` it should list nothing again except directories that existed before (`touch /tmp/marker` first).
</details>

<details><summary>Hint 3: a clean Ubuntu VM in two minutes</summary>

`multipass launch 24.04 --name clean1 && multipass shell clean1`, then `sudo apt-get install -y make git curl jq` (only what the README lists) and clone. Delete it afterwards with `multipass delete --purge clean1`. A cloned VM snapshot works too.
</details>

<details><summary>Hint 4: Rocky differences you may meet</summary>

`jq` is in the AppStream repository on Rocky 9; shellcheck needs EPEL; shfmt has no package (download the pinned release binary into `~/.local/bin`). awk is gawk, so test with mawk on Ubuntu as well.
</details>

<details><summary>Hint 5: docs/PYTHON.md</summary>

A table: command, lines, data shape (text lines / JSON / nested), state (none / files / long-lived), external commands, testability, decision. Apply the same criteria to each command so the reader can check your reasoning.
</details>
