# C01-LAB12 brewbase-mini - run it, extend it, break it

> Lesson: [C01-L12 Build a tiny client-server application](../../lessons/L12_Build_A_Tiny_Client_Server_Application.md) · Tier: `local-vm` · Cost: free · About 75 minutes · Status: draft

## Objective

Run the brewbase-mini server in your Ubuntu VM, use it with curl and the client script, add a `GET /hours` endpoint, and reach it from your host computer's browser. Then run a break script that leaves three faults behind and, starting only from a user's ticket, restore the menu in the host browser and explain each fault.

## Environment and cost

Your Ubuntu 24.04 Desktop VM from C01-L05 and its hypervisor (VirtualBox 7.x, Hyper-V or UTM), plus a browser on the host. Free. Everything stays on your own computer; nothing is exposed to your network if you follow the steps.

## Prerequisites

- C01-L12 sections 4 and 7 read (you will repeat the demonstration here as Parts A-C).
- curl installed in the VM and the course `labs` folder copied to `~/c01-labs`, both done in C01-LAB11.
- You can open two terminals in the VM and know Ctrl+C stops a program (C01-L08).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| Ubuntu | 24.04 LTS Desktop (guest) | The course VM `c01-ubuntu` (use your VM's name if different) |
| Python | 3.12 (preinstalled) | Runs server and client; standard library only |
| curl | 8.5.0 (Ubuntu package) | Installed in C01-LAB11 |
| ss | iproute2 6.1 (preinstalled) | Lists listening sockets |
| brewbase-mini v1 | `labs/_shared/brewbase-mini/v1/` | Server `brewbase_mini.py`, client `brewbase_client.py`; see that folder's README |
| Hypervisor | VirtualBox 7.x, Hyper-V (Windows 11 Pro/Enterprise) or UTM 4.x | For port forwarding or the VM's own IP |

## What you will build (sketch)

```text
Host computer                                 Ubuntu VM (c01-ubuntu)
┌───────────────────────────┐                 ┌──────────────────────────────────────────┐
│ browser                   │  VirtualBox NAT │  ~/brewbase-mini/                        │
│ http://127.0.0.1:8080/menu├────────────────►│    brewbase_mini.py  LISTEN 0.0.0.0:8080 │
│  (Hyper-V/UTM: VM's IP)   │ host 8080→8080  │    brewbase_client.py, curl (terminal 2) │
└───────────────────────────┘                 │    brewbase.env, start-server.sh (Part D)│
                                              └──────────────────────────────────────────┘
```

## Steps

Every command runs **inside the VM** unless the step says "host". Your PIDs, dates and VM address will differ from the examples.

### Part A: run it and talk to it

**A1. Make your working copy and start the server (terminal 1).**

```bash
# Ubuntu 24.04, terminal 1
mkdir -p ~/brewbase-mini
cp ~/c01-labs/_shared/brewbase-mini/v1/brewbase_*.py ~/brewbase-mini/
cd ~/brewbase-mini
python3 brewbase_mini.py
```

```text
brewbase-mini listening on http://0.0.0.0:8080
```

**Why:** the server binds port 8080 on all addresses (`0.0.0.0`) and waits. It keeps this terminal busy; each request will log a line here.

**A2. Look at the listening socket and its process (terminal 2).**

```bash
# Ubuntu 24.04, terminal 2
ss -ltnp | grep 8080
```

```text
LISTEN 0      5            0.0.0.0:8080       0.0.0.0:*    users:(("python3",pid=3127,fd=3))
```

**Why:** `-l` listening, `-t` TCP, `-n` numbers, `-p` process. Write the PID in your notes: you will meet a different `python3` on this port in Part D.

**A3. Request the menu and place orders.**

```bash
# Ubuntu 24.04, terminal 2
cd ~/brewbase-mini
curl -s http://127.0.0.1:8080/menu; echo
curl -i -X POST -H 'Content-Type: application/json' -d '{"item_id": 3}' http://127.0.0.1:8080/orders; echo
python3 brewbase_client.py order 1
python3 brewbase_client.py orders
```

```text
[{"id": 1, "name": "Espresso", "price_cents": 220}, {"id": 2, "name": "Flat white", "price_cents": 310}, {"id": 3, "name": "Chai latte", "price_cents": 340}]
HTTP/1.0 201 Created
Server: BaseHTTP/0.6 Python/3.12.3
Date: Thu, 12 Nov 2026 10:02:11 GMT
Content-Type: application/json
Content-Length: 52

{"id": 1, "item": "Chai latte", "status": "PENDING"}
HTTP 201  order #2: Espresso (PENDING)
HTTP 200  2 order(s)
  #1 Chai latte (PENDING)
  #2 Espresso (PENDING)
```

**Why:** curl and the client are two different clients speaking the same contract; the server cannot tell them apart and stores both orders in the same in-memory list.

### Part B: add `GET /hours`

**B1.** Stop the server (Ctrl+C in terminal 1). Open `~/brewbase-mini/brewbase_mini.py` in the Text Editor (`gedit ~/brewbase-mini/brewbase_mini.py &`).

**B2.** Below `ORDERS = []` add:

```python
HOURS = {"Mon-Fri": "07:00-18:00", "Sat-Sun": "08:00-16:00"}
```

**B3.** In `do_GET`, directly below the two lines of the `/menu` branch, add (8 spaces before `elif`, 12 before `self`):

```python
        elif self.path == "/hours":
            self.respond(200, HOURS)
```

**B4.** Save, check the syntax without running, start the server again, and test:

```bash
# Ubuntu 24.04, terminal 1
python3 -m py_compile ~/brewbase-mini/brewbase_mini.py && python3 ~/brewbase-mini/brewbase_mini.py
```

```bash
# Ubuntu 24.04, terminal 2
curl -s http://127.0.0.1:8080/hours; echo
```

```text
{"Mon-Fri": "07:00-18:00", "Sat-Sun": "08:00-16:00"}
```

**Why:** you followed the existing pattern: data plus one routing branch, answered through `respond()`. `py_compile` prints nothing when the file is valid Python and an error with a line number when not.

### Part C: reach it from the host

**C1. Test from the inside out first.** Inside the VM, use the VM's own address, which is the address the hypervisor delivers to:

```bash
# Ubuntu 24.04, terminal 2
hostname -I
curl -s http://10.0.2.15:8080/healthz; echo     # use YOUR first address from hostname -I
```

```text
10.0.2.15
{"status": "ok"}
```

**C2 (host). Open the path from the host.**

- *VirtualBox (NAT):* VM **Settings → Network → Adapter 1 → Port Forwarding** (switch the settings window to **Expert** mode if the button is missing) → **+** → Name `brewbase`, Protocol TCP, Host IP `127.0.0.1`, Host Port `8080`, Guest IP empty, Guest Port `8080` → OK. Or, from a host terminal while the VM runs:

  ```bash
  # Host terminal (Windows, macOS or Linux) with VirtualBox installed
  VBoxManage controlvm "c01-ubuntu" natpf1 "brewbase,tcp,127.0.0.1,8080,,8080"
  ```

  Then browse to `http://127.0.0.1:8080/menu` on the host.
- *Hyper-V (Default Switch), UTM (Shared Network) or Multipass:* no rule is needed; browse to `http://<VM address from hostname -I>:8080/menu`.

**Expected:** the host browser shows the three-item menu JSON, and terminal 1 logs a request from an address that is not `127.0.0.1` (`10.0.2.2` with VirtualBox NAT).

**C3.** Take a screenshot of the host browser showing the menu, and add `/hours` too. Leave the server running for Part D.

### Part D: the break

**D1. Run the break script.**

```bash
# Ubuntu 24.04, terminal 2
cd ~/c01-labs/LAB12_Brewbase_Mini_Run_It_Extend_It_Break_It
bash setup.sh
```

```text

=== Ticket BB-1042 (Priority 2) =====================================================
"Since this morning the menu page at http://127.0.0.1:8080/menu on my computer shows
 an error page instead of the menu. A colleague tidied up the brewbase-mini setup
 yesterday: it now starts with ~/brewbase-mini/start-server.sh and its settings are
 in ~/brewbase-mini/brewbase.env. Nothing else changed, as far as we know."
=====================================================================================
Diagnose from the symptom. Fix every fault you find, then run: bash check.sh
```

**What the script did (without telling you the faults):** it stopped your server (your edited `brewbase_mini.py` with `/hours` is kept), added `start-server.sh` and `brewbase.env` to `~/brewbase-mini`, and started things the way "the colleague" left them. Terminal 1 now shows your server as stopped.

**D2 (host). See the symptom.** Reload `http://127.0.0.1:8080/menu` (or the VM-address URL) in the host browser. Write down exactly what you see.

**D3. Diagnose inside out, collecting evidence before changing anything.** Useful commands, in the order of the debugging procedure in C01-L12 section 9:

```bash
# Ubuntu 24.04, terminal 2
ss -ltnp | grep -E ':808[0-9]'          # what listens, on which address and port, which PID?
ps -fp <PID>                            # the full command line of a PID from the line above
curl -i http://127.0.0.1:8080/menu      # who answers on 8080? read the status and the Server header
python3 ~/brewbase-mini/brewbase_client.py menu
cat ~/brewbase-mini/brewbase.env
cat ~/brewbase-mini/start-server.sh
tail ~/brewbase-mini/server.log
```

Questions to answer in your notes: Is brewbase-mini running at all? On which address and port? What is on port 8080, and is it brewbase-mini? Which of these explains what the host browser shows?

Two example outputs you may meet (yours depend on what you have already fixed):

```text
ERROR HTTP 404 from http://127.0.0.1:8080/menu is not JSON. Is this really brewbase-mini?
```

```text
HTTP/1.0 404 File not found
Server: SimpleHTTP/0.6 Python/3.12.3
```

**D4. Fix one thing at a time and re-test after each fix.** Stop a process you have identified with `kill <PID>` (it is yours, so no sudo is needed). Edit `brewbase.env` with the Text Editor. Start the server the colleague's way, in terminal 1, so you can see its log:

```bash
# Ubuntu 24.04, terminal 1
~/brewbase-mini/start-server.sh
```

If it prints `OSError: [Errno 98] Address already in use`, something still holds the port: back to `ss -ltnp`.

**D5. Verify from the user's point of view.** Inside the VM run `bash check.sh` (see Validation). Then, on the host, reload the menu URL. If the host still fails while `check.sh` passes, the remaining fault is between the host and the VM: re-read your forwarding rule (VirtualBox) or the VM's address (Hyper-V, UTM).

**D6 (VirtualBox only, optional fourth fault).** Ask a study partner (or do it yourself without looking at the result) to change the forwarding rule so the guest port is wrong, then find it from the symptom:

```bash
# Host terminal with VirtualBox; the VM must be running
VBoxManage controlvm "c01-ubuntu" natpf1 delete brewbase
VBoxManage controlvm "c01-ubuntu" natpf1 "brewbase,tcp,127.0.0.1,8080,,8090"
```

Expected symptom: inside the VM everything passes; the host browser shows "connection reset" or an empty response. Fix it in the Port Forwarding dialog (guest port 8080).

**D7. Explain each fault in one sentence** in your lab notebook: what it was, the evidence that showed it, and the fix. Use the incident-note format from C01-L06 for the whole ticket.

## Validation

Run the check inside the VM:

```bash
# Ubuntu 24.04
cd ~/c01-labs/LAB12_Brewbase_Mini_Run_It_Extend_It_Break_It
bash check.sh
```

It checks that `brewbase.env` sets port 8080 and does not restrict the address to loopback; that port 8080 is answered by brewbase-mini itself (its `/healthz` JSON, not another program's page); that `/menu` and your `/hours` work; that the server answers on the VM's own network address (the address the hypervisor delivers to); and that nothing is left on port 8081. Expected when everything is fixed:

```text
PASS /home/you/brewbase-mini/brewbase_mini.py exists
PASS brewbase.env sets BREWBASE_PORT=8080 (found '8080')
PASS brewbase.env lets the server listen on all addresses (found BREWBASE_HOST='0.0.0.0')
PASS port 8080 is answered by brewbase-mini (GET /healthz -> 200, Server: BaseHTTP/0.6 Python/3.12.3)
PASS GET /menu returns the menu as a JSON array (200)
PASS GET /hours returns JSON with status 200 (got 200)
PASS brewbase-mini answers on the VM's network address 10.0.2.15:8080, so the hypervisor can reach it
PASS nothing is left listening on port 8081
All checks passed. Now confirm the menu in your HOST browser (README, Validation).
```

Right after `setup.sh` the same check prints several `FAIL` lines; that is the starting point.

`check.sh` cannot see your host computer. Your lab is complete when:

- [ ] `check.sh` prints `All checks passed.`
- [ ] The host browser shows the menu again (screenshot).
- [ ] Your notes contain one sentence per fault: the fault, its evidence, its fix (three faults, four if you did D6).

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `ERROR: port 8080 is still in use by something this script did not start` from setup.sh | A server you started by another route (for example C01-LAB11's) still runs | Stop it (`bash ../LAB11_Talk_To_An_API_With_Curl/cleanup.sh`, or `ss -ltnp` and `kill <PID>`), then rerun `bash setup.sh` |
| `ERROR: .../_shared/brewbase-mini/v1 not found` | Only the LAB12 folder was copied | Copy the whole `labs` folder, including `_shared` |
| `Permission denied` running `~/brewbase-mini/start-server.sh` | The file lost its execute permission (for example copied through a shared folder) | `chmod +x ~/brewbase-mini/start-server.sh` (C01-L09) |
| `kill: (PID) - Operation not permitted` | That PID belongs to another user, so it is not one of the lab's processes | Re-read `ss -ltnp`; the lab's processes all belong to you |
| The browser shows an old result after a fix | Browser cache | Reload with Ctrl+F5 (Cmd+Shift+R on macOS) |
| `VBoxManage: error: A NAT rule of this name already exists` | The rule was added earlier | Delete it first: `VBoxManage controlvm "c01-ubuntu" natpf1 delete brewbase` |
| VirtualBox: "unable to connect" on the host | The host port 8080 is taken on the host, so VirtualBox could not open it | Use host port 18080 in the rule and browse `http://127.0.0.1:18080/menu` |

## Cleanup

```bash
# Ubuntu 24.04
cp ~/brewbase-mini/brewbase_mini.py ~/brewbase_mini_with_hours.py   # optional: keep your version for C01-L12's assignment
cd ~/c01-labs/LAB12_Brewbase_Mini_Run_It_Extend_It_Break_It
bash cleanup.sh
bash check.sh --cleaned
```

```text
stopped brewbase-mini
removed /home/you/brewbase-mini
PASS /home/you/brewbase-mini has been removed
PASS nothing listens on port 8080
PASS nothing listens on port 8081
```

Keep the VirtualBox forwarding rule if you like: C01-L18 uses port 8080 again. To remove it: `VBoxManage controlvm "c01-ubuntu" natpf1 delete brewbase`.

## Stretch goals

- Run a second copy on port 8081 (`BREWBASE_PORT=8081 python3 brewbase_mini.py`), place an order on each, and compare their `/orders`. What does this show about in-memory state?
- Start the server with `BREWBASE_PORT=80` as your normal user and read the error. Why does Linux refuse?
- In Firefox's developer tools (C01-L10), open the Network tab while loading `/menu` from the host and find the `Server` and `Content-Length` headers.
