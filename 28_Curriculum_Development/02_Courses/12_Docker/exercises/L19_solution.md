# C12-L19 Rootless orders-api will not start at boot: reference solution and marking notes

`labs/LAB19_Break_The_Machine_Rootless_Orders_Api_Will_Not_Start_At_Boot/solution.sh` applies this solution as root. The lab has **not been run on a Rocky Linux VM** yet; the error texts below are what the documentation and common experience indicate, and exact wording differs by Podman version.

## The four faults

| # | Symptom | Cause | Fix |
|---|---|---|---|
| 1 | Pull or start fails with a message about insufficient UIDs or GIDs in the user namespace (or "no subuid ranges found") | `brewops` has no lines in `/etc/subuid` and `/etc/subgid`, so Podman cannot map container IDs other than 0 | `usermod --add-subuids FIRST-LAST --add-subgids FIRST-LAST brewops` with a non-overlapping 65536-ID range; `podman system migrate` as `brewops` |
| 2 | `rootlessport cannot expose privileged port 80` (or `bind: permission denied`) | An unprivileged user cannot bind a host port below 1024 (`net.ipv4.ip_unprivileged_port_start` is 1024) | `PublishPort=8080:80`; nginx still listens on 80 inside the container |
| 3 | The service is active but `/healthz` returns 403 (or the content cannot be read); `ausearch -m avc` shows a denial | SELinux (enforcing) labels the home directory `user_home_t`, which the container process type may not read | `Volume=%h/orders-data:/usr/share/nginx/html:ro,Z`; run `systemctl --user daemon-reload` and restart |
| 4 | Works after a manual start; after reboot nothing answers; `Linger=no` | The user manager starts only on login without lingering | `sudo loginctl enable-linger brewops` (and keep `WantedBy=default.target`) |

The unit after fixes 2 and 3 is `files/orders-api.container.fixed`; compare it with `...broken`: only the `PublishPort` and `Volume` lines differ.

## Verification (final state)

- `grep brewops /etc/subuid /etc/subgid` shows a 65536 range in both files.
- `loginctl show-user brewops -p Linger` prints `Linger=yes`.
- `systemctl --machine=brewops@.host --user is-active orders-api.service` prints `active`.
- `curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/healthz` prints `200`.
- `getenforce` prints `Enforcing`.
- After `sudo reboot`, with nobody logged in as `brewops`, the same `curl` still prints 200.

## Marking notes (20 points)

- 8 points, two per fault: diagnosed from the symptom with an appropriate command, and fixed in the right place (no workaround).
- 4 points: reboot proof recorded (`who -b` or `uptime -s` shows a time after the fix, and the `curl` result).
- 5 points: runbook: four faults with symptom, command and fix in the learner's words; five-line checklist.
- 3 points: constraints respected: SELinux still enforcing, no `--privileged`, `seccomp=unconfined` or `label=disable`, no `chmod 777`, fully qualified image name.

Common deductions: switching SELinux to permissive "to test" and leaving it; lowering `ip_unprivileged_port_start` without discussing the host-wide effect; claiming the reboot works without having rebooted; `su - brewops` followed by confusion about the bus (the learner should recognise the session requirement); applying `:Z` to `/home/brewops` itself.

## Teaching notes

Fault 3 is the one learners cannot find from Podman's output, because the container starts normally. The path is: HTTP 403, then "permissions look right", then the question "what else decides access?", then SELinux. Ask for the AVC denial as evidence. Fault 1 is easily masked on hosts where the account was made through a tool that adds the range automatically; the lab removes it to make the failure visible. On Ubuntu SELinux is not enforcing, so fault 3 is absent there: say so rather than inventing a failure.
