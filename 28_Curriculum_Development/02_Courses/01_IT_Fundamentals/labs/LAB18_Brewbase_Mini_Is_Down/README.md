# C01-LAB18 Brewbase-mini is down

> Lesson: [C01-L18 Thinking in layers - diagnosing a failing system](../../lessons/L18_Thinking_In_Layers_Diagnosing_A_Failing_System.md) · Tier: `local-vm` · Cost: free · About 60 minutes per round · Status: draft

## Objective

Install brewbase-mini v2 as a service, confirm it works, then let a break script apply two random faults out of five. Starting only from the ticket "the menu page does not load", work through the layer checklist, restore the service so the host browser shows the menu again, and write an incident note that names both causes. Repeat with new fault combinations until the checklist is a habit.

## Environment and cost

Your Ubuntu 24.04 Desktop VM `c01-ubuntu` (C01-L05) with its hypervisor, and a browser on the host. Free. The lab needs `sudo` inside the VM. It cannot harm your VM's main disk: the "disk full" fault only fills brewbase-mini's own 16 MB data disk.

**Take a snapshot first** (C01-L06), for example named `before-lab18`. You should not need it, but it is the professional habit before any maintenance.

## Prerequisites

- C01-L18 read, especially sections 4.3 (the checklist), 4.5 (evidence) and 7 (the demonstration).
- curl installed and the course `labs` folder at `~/c01-labs` (C01-LAB11).
- A way to reach port 8080 of the VM from the host: the VirtualBox forwarding rule host `127.0.0.1:8080` → guest `8080` from C01-LAB12, or the VM's address with Hyper-V or UTM.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| Ubuntu | 24.04 LTS Desktop (guest) | systemd 255, NetworkManager, coreutils |
| Python | 3.12 (preinstalled) | Runs brewbase-mini v2; standard library only (including `sqlite3`) |
| brewbase-mini v2 | `labs/_shared/brewbase-mini/v2/` | `install.sh`, `break.sh`, `uninstall.sh`; see that folder's README |
| curl | 8.5.0 | For tests and `check.sh` |
| systemctl, journalctl, ss, df, du, ls, stat, hostname, nmcli | Preinstalled | The evidence tools from C01-L07 to L12 |

## What you will build (sketch)

```text
Host browser ──► (forwarding rule or VM address) ──► c01-ubuntu
                                                       │ 1 network: guest address
                                                       │ 2 OS: /var/lib/brewbase-mini (16 MB data disk)
                                                       │ 3 process: brewbase-mini.service (user brewbase)
                                                       │ 4 port: 0.0.0.0:8080 from /etc/brewbase-mini/brewbase.env
                                                       │ 5 application: /, /healthz, /menu, /orders
                                                       │ 6 data: /var/lib/brewbase-mini/brewbase.db (SQLite)
```

## Steps

All commands run **inside the VM** unless marked "host". Outputs show examples; your times, PIDs and addresses differ.

### Step 1: open your incident notebook

Create a file such as `~/notes/lab18-round1.txt` and paste the C01-L06 incident template into it. Add a `Timeline:` section where you will write `HH:MM what I checked or changed: what I saw` as you go.

### Step 2: set up and break

```bash
# Ubuntu 24.04
cd ~/c01-labs/LAB18_Brewbase_Mini_Is_Down
bash setup.sh
```

```text
== Installing brewbase-mini v2 (a fresh install resets any earlier faults)
[sudo] password for you:
== 1/6 stop any earlier installation (and undo a network fault left by break.sh)
...
HTTP 200  {"status": "ok", "version": 2}
brewbase-mini v2 is installed and healthy: open http://127.0.0.1:8080/ in the VM's browser
== Before the break: the menu page works
<!doctype html><meta charset=utf-8><title>Brewbase menu</title><h1>Brewbase menu</h1><table><tr><td>Espresso</td><td>2.40 ...
brewbase-mini has been broken with 2 fault(s). Start from the symptom; 'sudo bash break.sh --reveal' shows them afterwards.

=== Ticket BB-2071 (Priority 1) ======================================================
"The menu page does not load. Customers at the counter screen see an error instead of
 the menu, and the host browser at http://127.0.0.1:8080/ (or http://<VM address>:8080/)
 fails too. We had a maintenance window last night. Please restore service and send us
 an incident note."
======================================================================================
Work through the layer checklist in C01-L18. Collect evidence before changing anything.
When the menu loads again from the host, run: bash check.sh
```

**Why:** `setup.sh` runs `install.sh` (a fresh, healthy service; any earlier faults are wiped), proves the page works, then runs `break.sh`, which picks two faults at random and does not print them. If you want to practise a particular fault, name them: `LAB18_FAULTS=port,disk bash setup.sh` (names: `network`, `disk`, `stopped`, `port`, `db`).

### Step 3: reproduce the symptom (host and VM)

1. **Host:** load `http://127.0.0.1:8080/` (VirtualBox) or `http://<VM address>:8080/` (Hyper-V, UTM). Write down exactly what the browser says.
2. **VM:** `curl -i http://127.0.0.1:8080/` and write down the output.

### Step 4: walk the checklist, evidence first

For each layer, run the read-only commands, write the time and the key line of output in your timeline, and decide "healthy" or "not healthy". Do not fix anything yet unless the layer is clearly broken; even then, write the evidence down first.

| Layer | Commands (read-only) |
|---|---|
| 1 Virtual hardware and network | Hypervisor: VM running, adapter connected? Guest: `hostname -I`, `ip -brief address`, `nmcli networking` |
| 2 Operating system | `df -h / /var/lib/brewbase-mini`, `findmnt /var/lib/brewbase-mini`, `free -h` |
| 3 Process | `systemctl status brewbase-mini --no-pager`, `systemctl is-enabled brewbase-mini` |
| 4 Port | `ss -ltnp`, `cat /etc/brewbase-mini/brewbase.env` |
| 5 Application | `curl -i http://127.0.0.1:8080/healthz`, `journalctl -u brewbase-mini -n 30 --no-pager` |
| 6 Data | `ls -l /var/lib/brewbase-mini/`, `grep '^User=' /etc/systemd/system/brewbase-mini.service` |

If a layer is unhealthy and you need more detail: `sudo du -ah /var/lib/brewbase-mini | sort -h | tail` lists the largest items on the data disk; `systemctl status` and the journal tell you why a process exits.

### Step 5: fix one thing, re-test, repeat

Fix the **lowest** unhealthy layer first, with one change, using the fixes you learned in C01-L18 section 7.6. After each change:

```bash
# Ubuntu 24.04
systemctl is-active brewbase-mini
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/
```

Then walk the checklist again from layer 1: there are two faults, and the second may only show itself once the first is fixed. Write each change, with the time, in your timeline.

Remember: settings are read at start-up (`sudo systemctl restart brewbase-mini` after editing the settings file), and a service in a restart loop retries by itself every 3 seconds once its cause is gone.

### Step 6: verify as the user

1. **Host:** reload the menu page. It must show "Brewbase menu" and the items. Take a screenshot.
2. **VM:** place a test order, which proves the data layer can write:

   ```bash
   # Ubuntu 24.04
   python3 /opt/brewbase-mini/brewbase_client.py order 3
   ```

   ```text
   HTTP 201  order #1: Americano (PENDING)
   ```

3. Run the check (next section).

### Step 7: write the incident note, then compare

Finish the note: summary, impact, timeline, evidence, a cause line per fault (with its layer), fix, verification, prevention. **Only then** look at the answer:

```bash
# Ubuntu 24.04
sudo bash ~/c01-labs/_shared/brewbase-mini/v2/break.sh --reveal
```

```text
faults applied 2026-11-12 10:31: disk port
```

Did you find both? If not, which evidence would have shown the one you missed?

### Step 8: another round

Run `bash setup.sh` again for a new random pair. Three rounds cover most of the five faults.

## Validation

```bash
# Ubuntu 24.04
cd ~/c01-labs/LAB18_Brewbase_Mini_Is_Down
bash check.sh
```

`check.sh` needs no `sudo` and changes nothing except placing one test order. It checks each layer from the outside: the VM has a network address; the data disk is mounted with at least 1 MiB free; the service is active and enabled; the settings use `0.0.0.0` and port 8080, and something listens there; the database belongs to the `brewbase` account; and, through the VM's network address, `/healthz` answers 200, the menu page loads and a test order is saved (201). Expected when everything is fixed:

```text
PASS layer 1 network: the VM has a network address (10.0.2.15)
PASS layer 2 OS: data disk /var/lib/brewbase-mini has 13502 KiB free
PASS layer 3 process: service is active
PASS layer 3 process: service is enabled at boot
PASS layer 4 port: settings use port 8080
PASS layer 4 port: settings listen on all addresses
PASS layer 4 port: something listens on 0.0.0.0:8080
PASS layer 6 data: /var/lib/brewbase-mini/brewbase.db belongs to the service account
PASS layer 5 application: GET http://10.0.2.15:8080/healthz -> 200
PASS layer 5 application: the menu page loads from http://10.0.2.15:8080/
PASS layer 6 data: a test order is saved (POST /orders -> 201)
All checks passed. Confirm the menu in your HOST browser and finish your incident note.
```

Right after `setup.sh`, the same command prints `FAIL` lines for the layers that are broken (that is the point; try it if you are curious, but it gives hints, so the honest way is to diagnose first and check last).

Your lab is complete when:

- [ ] `check.sh` prints `All checks passed.`
- [ ] The host browser shows the menu page (screenshot).
- [ ] Your incident note names both causes that `break.sh --reveal` lists, each with its layer and evidence, and has a timestamped timeline and at least one prevention idea per cause.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `ERROR: .../_shared/brewbase-mini/v2 not found` | Only the LAB18 folder was copied | Copy the whole `labs` folder, including `_shared` |
| `ERROR: curl is missing` | C01-LAB11 not done on this VM | `sudo apt install -y curl` |
| `sudo: a password is required` / `is not in the sudoers file` | Your VM user is not an administrator | Use the user created during installation in C01-L05 |
| `mount: ... failed to setup loop device` during install | Very unusual on Ubuntu 24.04; loop devices are disabled | Reboot the VM and run `bash setup.sh` again |
| `journalctl` shows nothing or a permissions message | Your user is not in the `adm` group | `sudo journalctl -u brewbase-mini -n 30 --no-pager` |
| `start request repeated too quickly` | Several manual restarts in a row while the cause was still present | Fix the cause, then `sudo systemctl reset-failed brewbase-mini` and `sudo systemctl start brewbase-mini` |
| `check.sh` passes but the host browser still fails | The path between host and VM: forwarding rule, a changed VM address (Hyper-V), browser cache | Check the rule or `hostname -I`; reload with Ctrl+F5 |
| Stuck for more than 20 minutes | It happens | Write down what you know per layer, re-read C01-L18 section 7.6, then `break.sh --reveal` and work out which evidence you missed |
| You want to start completely fresh | | `bash setup.sh` reinstalls and breaks again; `bash cleanup.sh` removes everything |

## Cleanup

```bash
# Ubuntu 24.04
cd ~/c01-labs/LAB18_Brewbase_Mini_Is_Down
bash cleanup.sh
bash check.sh --cleaned
```

```text
networking turned back on            (only if a network fault was still applied)
Removed "/etc/systemd/system/multi-user.target.wants/brewbase-mini.service".
brewbase-mini v2 removed
PASS the service unit is gone
PASS /opt/brewbase-mini is gone
PASS the data disk is unmounted
PASS /etc/fstab is clean
PASS user brewbase is gone
PASS nothing listens on port 8080
```

`cleanup.sh` runs `uninstall.sh`, which removes the service, its files, the data disk image and its `/etc/fstab` line, and the `brewbase` account, and turns guest networking back on if a fault left it off. Keep your incident notes: they are portfolio material. You may delete the `before-lab18` snapshot once you are done (C01-L06). C01-SV2 uses this same installation and break script with two unseen faults.

## Stretch goals

- Run a round with `LAB18_FAULTS=stopped,disk` and explain in your note why the second fault was invisible until the first was fixed.
- While a fault is applied, call `curl -s http://127.0.0.1:8080/healthz` in a loop (`for i in 1 2 3 4 5; do curl -s ...; echo; sleep 1; done`) and describe what a monitoring system polling `/healthz` would have seen and when.
- Write a small Bash script, `bbcheck.sh`, that runs your runbook's read-only commands in order and prints one line per layer. (C06 teaches Bash scripting properly; `check.sh` is an example to read.)
- Look at `/etc/systemd/system/brewbase-mini.service` and explain each line, using C01-L09 section 4.7.
