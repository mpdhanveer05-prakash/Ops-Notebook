# C12-L19 Rootless orders-api will not start at boot: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: getting a proper session</summary>

`systemctl --user` talks to the user's own systemd instance, which exists only while the user has a login session (or lingering is on). `su - brewops` does not create one. Use `sudo machinectl shell brewops@` or SSH. From root you can also use `systemctl --machine=brewops@.host --user ...`, but that needs the user manager to be running.
</details>

<details>
<summary>Hint 2: where to look first</summary>

`systemctl --user status orders-api.service` shows the state; `journalctl --user -u orders-api.service -e` shows Podman's message. Read the **first** error line, not the last one. If the unit does not exist at all, check the file location and run `/usr/libexec/podman/quadlet -dryrun -user`.
</details>

<details>
<summary>Hint 3: the message about UIDs</summary>

It means the account cannot build a full user-namespace mapping. Look at `/etc/subuid` and `/etc/subgid`. The format is `user:first:count`. As root, `usermod --add-subuids` and `--add-subgids` take ranges such as `FIRST-LAST`. Choose a range that does not overlap another line in either file (add the first and the count of the last line to find a free start). Afterwards run `podman system migrate` as `brewops`.
</details>

<details>
<summary>Hint 4: port 80</summary>

A rootless process cannot bind host ports below 1024 by default. `PublishPort=HOST:CONTAINER`: only the **host** number needs to change; nginx still listens on 80 inside its own namespace. The checker expects a host port of 1024 or more, and `curl` in the assignment uses 8080.
</details>

<details>
<summary>Hint 5: it runs but /healthz is not 200</summary>

Check which status you get. 404 means the file is missing; 403 on an SELinux host usually means the label. Run `getenforce` and `ls -Zd ~/orders-data`. The volume option you want is `Z`, appended after `ro`: `...:ro,Z`. Do not change SELinux to permissive.
</details>

<details>
<summary>Hint 6: works now, but will it survive a reboot?</summary>

Run `loginctl show-user brewops -p Linger`. If it says `no`, nothing starts the user's systemd instance at boot. The fix is one command as root. After that, reboot and test from outside without logging in as `brewops`; logging in would start the user manager and hide the problem.
</details>

<details>
<summary>Hint 7: the runbook</summary>

Four short paragraphs, one per fault: symptom, command that found the cause, fix. Then five checklist lines for the next service (account with home and ID range, unit with high port and label, restart and install settings, lingering, reboot test). Include the reboot evidence lines.
</details>
