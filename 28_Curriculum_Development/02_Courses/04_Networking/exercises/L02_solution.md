# C04-L02 Practical Assignment: Reference Solution

## Acceptance criteria

- A TCP listener runs on port 8080 inside namespace h1.
- A message sent from h2 appears in h1's terminal.
- `ss -tulnp` inside h1 shows the `nc` process listening on 8080.
- A tcpdump capture on h1's veth interface shows the TCP handshake and data.
- A netplan file at `/etc/netplan/60-lab.yaml` persists `10.100.2.1/24` on the second interface.
- `netplan generate` completes without errors.

---

## Step 1: Install netcat and start the listener

```bash
# Install netcat (if not already installed)
sudo apt-get install -y netcat-openbsd

# Terminal 1: start a persistent listener inside h1
sudo ip netns exec h1 nc -lk 8080
```

Leave this terminal open; it displays incoming messages.

---

## Step 2: Connect from h2 and send a message

```bash
# Terminal 2 (new tab or window): connect from h2 and send a message
sudo ip netns exec h2 bash -c 'echo "hello from h2" | nc 10.100.1.1 8080'
```

Expected result: the string `hello from h2` appears in Terminal 1 (the h1 listener output).

---

## Step 3: Inspect the socket with ss

```bash
# In Terminal 2, while the listener is still running in Terminal 1:
sudo ip netns exec h1 ss -tulnp
```

Expected output (abbreviated):

```text
Netid  State   Recv-Q Send-Q  Local Address:Port  Peer Address:Port  Process
tcp    LISTEN  0      10      0.0.0.0:8080         0.0.0.0:*          users:(("nc",pid=12345,fd=3))
```

Key fields: `LISTEN` state, port `8080`, process `nc`.

---

## Step 4 and 5: Capture the TCP exchange

Run tcpdump in h1 while sending another message from h2:

```bash
# Terminal 2: start the capture first (5 packets)
sudo ip netns exec h1 tcpdump -n -c5 -i veth-h1 &

# Then immediately send the message from h2
sudo ip netns exec h2 bash -c 'echo "captured" | nc 10.100.1.1 8080'

# Wait for tcpdump to finish
wait
```

Expected output:

```text
09:14:22.123456 IP 10.100.1.2.49832 > 10.100.1.1.8080: Flags [S], seq 1234567890, win 65495, ...
09:14:22.123490 IP 10.100.1.1.8080 > 10.100.1.2.49832: Flags [S.], seq 987654321, ack 1234567891, ...
09:14:22.123510 IP 10.100.1.2.49832 > 10.100.1.1.8080: Flags [.], ack 987654322, ...
09:14:22.123540 IP 10.100.1.2.49832 > 10.100.1.1.8080: Flags [P.], seq ..., length 9  (the data)
09:14:22.123610 IP 10.100.1.1.8080 > 10.100.1.2.49832: Flags [.], ack ..., ...
```

The flags: `[S]` = SYN, `[S.]` = SYN-ACK, `[.]` = ACK, `[P.]` = PSH+ACK (data).

---

## Step 6: Write the persistent netplan file

First, find the name of the second interface:

```bash
ip -br link
```

Example output:

```text
lo               UNKNOWN        00:00:00:00:00:00
enp0s3           UP             08:00:27:4e:1b:2c
enp0s8           UP             08:00:27:9d:3a:10
```

Use the name of the second Ethernet interface (`enp0s8` here; yours may differ):

```bash
sudo tee /etc/netplan/60-lab.yaml > /dev/null <<'EOF'
network:
  version: 2
  ethernets:
    enp0s8:
      dhcp4: false
      addresses:
        - 10.100.2.1/24
EOF
```

Validate and apply:

```bash
sudo netplan generate   # exits silently if YAML is valid
sudo netplan apply
```

Confirm:

```bash
ip -br addr show dev enp0s8
```

Expected:

```text
enp0s8           UP             08:00:27:9d:3a:10 10.100.2.1/24
```

---

## Marking notes

| Criterion | Evidence |
|-----------|---------|
| Listener running in h1 | `ss -tulnp` output showing nc on port 8080 |
| Message received | The word "hello from h2" or "captured" appears in the h1 terminal |
| Capture shows handshake | `[S]`, `[S.]`, `[.]` sequence in tcpdump output on h1's interface |
| Data transfer visible | A `[P.]` packet with non-zero length in the capture |
| Netplan file created | `/etc/netplan/60-lab.yaml` exists and parses without error |
| Address persisted | `ip -br addr show dev enp0s8` shows `10.100.2.1/24` |

Deduct one mark if: the namespace (`h1`/`h2`) is specified incorrectly, `netplan generate` fails, or the capture shows only one direction of traffic (the capture point is wrong).
