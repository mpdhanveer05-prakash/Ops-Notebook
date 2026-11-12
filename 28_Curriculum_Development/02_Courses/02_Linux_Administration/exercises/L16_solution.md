# C02-L16 Practical assignment: reference solution

Open only after your own attempt. Numbers are examples for the C02 orders-api stub on ubu1; your measurements decide your values.

## Measurements (example)

```text
Baseline   free -h: available 1.4Gi; swap 2.0Gi, 0B used; vmstat si/so 0
           systemctl status brewbase-orders: Memory: 41.2M (max: 256.0M)
           ps -o rss -C python3 (the service): 41380 KiB
Under load (2 min, 2 parallel curl loops), MemoryCurrent every 10 s:
           43.1, 44.0, 44.6, 45.2, 45.2, 45.5, 45.6, 45.6, 45.7, 45.7, 45.8, 45.8 MiB
Peak:      45.8 MiB; growth flattens (the bounded render cache keeps 8 x 4 MiB)
```

## Limit proposal (example)

```ini
# /etc/systemd/system/brewbase-orders.service.d/20-memory.conf
[Service]
MemoryHigh=96M
MemoryMax=128M
MemorySwapMax=0
OOMScoreAdjust=200
```

Reasoning: the observed peak is about 46 MiB with a flat curve. `MemoryHigh=96M` (about 2x peak) leaves room for traffic spikes and throttles before the hard limit; `MemoryMax=128M` is the ceiling that contains a leak. The service is stateless and restarts in under a second, so swap would only make it slow: `MemorySwapMax=0`. In a whole-server shortage it should die before the database or `sshd`, hence a positive `OOMScoreAdjust=200`. (Keeping the course's original `MemoryMax=256M` is also acceptable if justified.)

```bash
sudo systemctl edit brewbase-orders        # paste the [Service] lines
sudo systemctl restart brewbase-orders
systemctl cat brewbase-orders              # shows the drop-in
# repeat the load; then:
curl -s http://127.0.0.1:3000/healthz
systemctl show brewbase-orders -P Result   # success
sudo journalctl -k --since -10min | grep -i oom || echo "no OOM events"
```

## Detection without logging in

The unit's result changes to `oom-kill` and the kernel logs `Memory cgroup out of memory: Killed process ... (python3)` with the service's cgroup. Forward the journal to a central log system and alert on that message for any unit, or export systemd unit states and restarts as metrics and alert on an OOM-kill or restart counter increasing (C25 builds both). The on-call engineer then sees the service, the time and the memory size at the kill before opening a shell.

## Marking notes

- Limits must follow from measurements; arbitrary numbers lose marks.
- The drop-in must be a drop-in (not an edit of the main unit) and shown with `systemctl cat`.
- Any `OOMScoreAdjust=` value is acceptable with a sound reason; `-1000` for a stateless API is not.
