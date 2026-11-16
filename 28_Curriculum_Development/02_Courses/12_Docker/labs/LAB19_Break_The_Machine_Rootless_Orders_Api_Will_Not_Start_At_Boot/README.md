# C12-LAB19: Break the machine: rootless orders-api will not start at boot

## Objective

A colleague set up a rootless, Quadlet-managed `orders-api` for the account `brewops`, and it does not work. Find and fix four rootless-specific faults from their symptoms, **reboot**, and prove that the service comes back by itself with nobody logged in.

## Environment and cost

- Tier: local-vm. Cost: free. Public image `docker.io/library/nginx:1.27-alpine`; no accounts.
- A **disposable Rocky Linux 9 VM** with root (sudo), systemd, SELinux in enforcing mode, internet access and Podman 4.4 or newer (`sudo dnf install -y podman` if absent). The scripts also run on Ubuntu 24.04 with Podman, but SELinux is not enforcing there, so the label fault does not appear.
- **Do not run on a machine you care about:** `setup.sh` creates a local user and edits `/etc/subuid` and `/etc/subgid`; `cleanup.sh` deletes that user.
- Time: 75 to 100 minutes including the reboot.

## Status

Automation level `partial`. The scripts are syntax-checked and their text parsing (the port, label and range checks) was exercised on sample files. They have **not been run on a Rocky Linux VM**, and Podman's exact error wording may differ from what is shown here.

## Prerequisites

C12-L18 and the L19 lesson text; Linux users and systemd services (C02).

## What you will build

A working rootless service: user `brewops` runs `orders-api` (nginx serving `/healthz` from `~/orders-data`) as a Quadlet unit `~/.config/containers/systemd/orders-api.container`, reachable on `127.0.0.1:8080`, started at boot by the user's systemd instance, plus `RUNBOOK.md`.

## Steps

1. Create the broken environment (as root).

   ```bash
   sudo bash setup.sh
   sudo bash check.sh
   ```

   Expected: `setup: done. Account brewops (uid <n>) has a broken rootless orders-api unit.` Then `check.sh` prints several `FAIL` lines and `N check(s) failed`.

2. Open a real session as `brewops`.

   ```bash
   sudo machinectl shell brewops@
   ```

   (`su - brewops` is **not** enough: it does not create a user session, so `systemctl --user` cannot reach the user manager. If `machinectl` is not installed, use SSH to `localhost` with a password you set for `brewops`.)

3. Start the service and read the first symptom.

   ```bash
   systemctl --user daemon-reload
   systemctl --user start orders-api.service
   systemctl --user status orders-api.service --no-pager
   journalctl --user -u orders-api.service -e --no-pager | tail -n 20
   ```

   Do not guess. The error names the cause. Fix **one** fault, repeat, read the next error. Faults appear in this order of the flow, but you may meet them in another order: ID range (pull or start fails), privileged port, SELinux label (starts, but the content is not readable), lingering (works now, gone after reboot).

4. Tools for each fault (the lesson's section 5.2 has the table):

   - range: `grep brewops /etc/subuid /etc/subgid` (as root: `usermod --add-subuids FIRST-LAST --add-subgids FIRST-LAST brewops`, picking a 65536-ID range that overlaps nobody; then `podman system migrate` as `brewops`)
   - port: `sysctl net.ipv4.ip_unprivileged_port_start`; edit `PublishPort=`
   - label: `getenforce`, `ls -Zd ~/orders-data`, `curl -sI http://127.0.0.1:8080/healthz`, `sudo ausearch -m avc -ts recent`; edit `Volume=`
   - linger: `loginctl show-user brewops -p Linger`; `sudo loginctl enable-linger brewops`

5. After every edit of the `.container` file run `systemctl --user daemon-reload` and restart the service. Confirm:

   ```bash
   curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/healthz
   ```

   Expected: `200`.

6. Write `/home/brewops/RUNBOOK.md` (150 to 300 words): for each fault, the symptom, the command that found the cause and the fix; then a five-line host build checklist.

7. Run `sudo bash check.sh` (from your admin session). All checks except the reboot proof can pass now.

8. **Reboot** the VM (`sudo reboot`). Do **not** log in as `brewops`. After it is up, from the VM console as an admin or from another host: `curl -s http://<vm-address>:8080/healthz` (open port 8080 in the VM firewall if testing from another host) and `systemctl --machine=brewops@.host --user is-active orders-api.service`. Record `who -b` and the results in the runbook.

## Validation

`sudo bash check.sh` verifies: subordinate ranges of at least 65536 IDs for `brewops` in both files; the unit's host port is 1024 or higher; the bind mount has a `Z` or `z` option; lingering is on; the image name is fully qualified; no privileged or confinement opt-out appears; SELinux is enforcing; the service is `active`; `/healthz` returns 200; and `RUNBOOK.md` has 150 to 400 words. Directly after `setup.sh` the check **fails**.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Failed to connect to bus: No medium found` as `brewops` | You used `su` or `sudo -u`, not a login session | Use `machinectl shell brewops@` or SSH |
| Unit "not found" | The `.container` file is in the wrong place, or has a syntax error | It must be `~/.config/containers/systemd/orders-api.container`; run `/usr/libexec/podman/quadlet -dryrun -user` |
| The service is `activating` for minutes | The first image pull is slow | Wait up to `TimeoutStartSec` (300 s); `podman images` shows progress when done |
| `healthz` returns 403 after the port is fixed | The label fault | `:Z` on the `Volume=` line; verify with `ls -Zd` |
| `healthz` is 404 | The `healthz` file is missing or the bind mount is empty | `ls -l /home/brewops/orders-data` |
| Port 8080 already in use | Another service on the VM | Stop it, or choose another high port **and** update `check.sh` |
| After the reboot, nothing answers | Lingering is not on, or the unit has no `[Install]` section | `loginctl show-user brewops -p Linger`; keep `WantedBy=default.target` |

## Cleanup

```bash
sudo bash cleanup.sh
sudo bash check.sh --cleaned
```

Removes the service, disables lingering, deletes the account, its home and its ID ranges.

## Stretch goals

- Move the data into a Quadlet `.volume` unit and join a `.network` unit; observe the generated service names.
- Add `AutoUpdate=registry` and run `podman auto-update --dry-run`.
- Lower `net.ipv4.ip_unprivileged_port_start` to 80 on the VM, publish port 80 and note which other processes gain the right to bind low ports; then revert.
- Run `podman kube generate` for the container and read the YAML.
