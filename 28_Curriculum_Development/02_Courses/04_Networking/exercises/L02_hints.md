# C04-L02 Practical Assignment: Hints

These hints are graded from least to most revealing. Try each step before reading the next one.

---

## Step 1: Install netcat and start a listener in h1

<details>
<summary>Hint 1.1 — Installing netcat</summary>

Ubuntu 24.04 ships `netcat-openbsd`. Install it with:

```bash
sudo apt-get install -y netcat-openbsd
```

Verify: `nc --version` should print `OpenBSD netcat`.
</details>

<details>
<summary>Hint 1.2 — Starting a listener inside a namespace</summary>

To run a command inside a network namespace, use `sudo ip netns exec <name> <command>`. To start a persistent TCP listener on port 8080 inside h1:

```bash
sudo ip netns exec h1 nc -lk 8080
```

The `-l` flag means "listen" and `-k` means "keep listening after the first connection closes". Leave this terminal open; it will display messages from connecting clients.
</details>

<details>
<summary>Hint 1.3 — Verifying the listener is active</summary>

In a second terminal, check that port 8080 is listening inside h1:

```bash
sudo ip netns exec h1 ss -tulnp
```

You should see a line like `tcp LISTEN ... 0.0.0.0:8080 ... nc`.
</details>

---

## Step 2: Connect from h2 and send a message

<details>
<summary>Hint 2.1 — Connecting from h2</summary>

You need to run `nc` inside h2. The address of h1 on the veth pair is `10.100.1.1`. The command pipes a string directly into the connection and closes:

```bash
sudo ip netns exec h2 bash -c 'echo "hello from h2" | nc 10.100.1.1 8080'
```

The `bash -c '...'` wrapper lets the shell handle the pipe (`|`) inside the namespace.
</details>

<details>
<summary>Hint 2.2 — The message does not appear in h1's terminal</summary>

If nothing appears in the h1 terminal, first check that:
1. The veth pair is up: `sudo ip -n h1 link show` and `sudo ip -n h2 link show` — both interfaces must show `UP LOWER_UP`.
2. h1 has the address: `sudo ip -n h1 addr show` — should show `10.100.1.1/30`.
3. h2 has the address: `sudo ip -n h2 addr show` — should show `10.100.1.2/30`.

If an interface shows `DOWN` or `NO-CARRIER`, bring it up:
```bash
sudo ip -n h1 link set veth-h1 up
sudo ip -n h2 link set veth-h2 up
```
</details>

---

## Step 3: Use ss inside h1 to inspect the socket

<details>
<summary>Hint 3.1 — What flags show the listening socket with its process?</summary>

The flags `-tulnp` break down as:
- `-t` — TCP only
- `-u` — UDP only (include so the column headers are consistent)
- `-l` — listening sockets only
- `-n` — numeric ports (show `8080` not `http-alt`)
- `-p` — process name and PID

Run:
```bash
sudo ip netns exec h1 ss -tulnp
```

The `nc` process should appear next to port 8080.
</details>

---

## Step 4 and 5: Capture the TCP exchange with tcpdump

<details>
<summary>Hint 4.1 — Running tcpdump inside a namespace</summary>

Use `ip netns exec` just as you did for `nc` and `ss`:

```bash
sudo ip netns exec h1 tcpdump -n -c5 -i veth-h1
```

`-n` suppresses DNS lookup, `-c5` captures 5 packets and stops, `-i veth-h1` specifies the interface inside h1.
</details>

<details>
<summary>Hint 4.2 — What to look for in the capture</summary>

While tcpdump is running, send another message from h2. You should see at least three packets:
1. `SYN` from 10.100.1.2 to 10.100.1.1 port 8080 (TCP connection open)
2. `SYN-ACK` from 10.100.1.1 to 10.100.1.2
3. `ACK` completing the handshake
4. `PSH,ACK` carrying the "hello from h2" message
5. `FIN,ACK` closing the connection

If you only see SYN and no SYN-ACK, the listener may have exited. Restart it.
</details>

---

## Step 6: Write a persistent netplan address

<details>
<summary>Hint 6.1 — Netplan file structure</summary>

Netplan files live in `/etc/netplan/`. Use a numeric prefix like `60-lab.yaml` (higher numbers override lower ones). A minimal static address for `enp0s8`:

```yaml
network:
  version: 2
  ethernets:
    enp0s8:
      dhcp4: false
      addresses: [10.100.2.1/24]
```

Replace `enp0s8` with the actual name shown by `ip -br link` for the second interface on your VM.
</details>

<details>
<summary>Hint 6.2 — Validating and applying the file</summary>

Before applying, validate:
```bash
sudo netplan generate
```

If that succeeds silently, apply:
```bash
sudo netplan apply
```

Confirm the address appeared:
```bash
ip -br addr show dev enp0s8
```

You should see `10.100.2.1/24` in the `UP` state.
</details>

<details>
<summary>Hint 6.3 — Common YAML errors</summary>

The most common mistake is wrong indentation. YAML requires consistent spaces (not tabs). Each level adds two spaces. If `sudo netplan generate` prints "mapping values are not allowed here", a colon is in the wrong place or indentation is inconsistent. Use `cat -A /etc/netplan/60-lab.yaml` to reveal tabs (`^I`) and trailing spaces.
</details>
