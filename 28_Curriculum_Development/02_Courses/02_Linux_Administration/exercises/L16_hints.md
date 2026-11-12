# C02-L16 Practical assignment: hints

<details><summary>Hint 1: recording memory over time</summary>

`for i in $(seq 12); do echo "$(date +%T) $(systemctl show brewbase-orders -P MemoryCurrent)"; sleep 10; done | tee mem.txt` prints bytes every 10 seconds. Divide by 1,048,576 for MiB. Run the load loop in another terminal at the same time.
</details>

<details><summary>Hint 2: a load loop</summary>

`while true; do curl -s -o /dev/null -X POST -H 'Content-Type: application/json' -d '{"item":"latte"}' http://127.0.0.1:3000/orders; done` (stop with Ctrl+C). Several loops in parallel add more load.
</details>

<details><summary>Hint 3: choosing limits</summary>

A common pattern: `MemoryHigh=` about 1.5 to 2 times the observed peak, `MemoryMax=` 25-50% above `MemoryHigh=`. A small stateless API rarely needs swap: `MemorySwapMax=0` gives a clean, visible failure. Write down why your numbers are what they are.
</details>

<details><summary>Hint 4: OOMScoreAdjust</summary>

Ask: if the whole server ran out of memory, should this service die before or after others? A stateless API that systemd restarts quickly is a reasonable earlier victim than a database (positive or zero); a database or `sshd` deserves a negative value.
</details>

<details><summary>Hint 5: detection without logging in</summary>

The evidence exists in the unit's result and the kernel log; the question is how it reaches you: a journal forwarder or log pipeline with an alert on `oom-kill`, or a metrics exporter that reports systemd unit states and OOM events (C25).
</details>
