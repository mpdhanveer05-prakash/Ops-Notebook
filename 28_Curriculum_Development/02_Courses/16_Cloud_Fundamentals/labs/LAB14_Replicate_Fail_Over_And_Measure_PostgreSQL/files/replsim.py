#!/usr/bin/env python3
"""replsim.py: a deterministic model of primary/replica replication, used by C16-LAB14 when Docker is not available.
It is a MODEL (arithmetic over timestamps), not a database. It answers: if the primary dies at time T, how many orders
that the customer was told were saved are missing on the replica, and how long are orders refused?

  python3 replsim.py --mode async --rate 40 --lag-ms 250 --fail-at 10 --detect-s 5 --promote-s 2 --reconnect-s 3
  python3 replsim.py --mode sync  --rate 40 --rtt-ms 2   --fail-at 10 ...

Orders arrive at --rate per second. Async: the primary acknowledges at once; the replica has an order lag-ms later (with a
seeded +-50% jitter). Sync: the primary acknowledges only after the replica confirms (rtt-ms later), so every acknowledged
order is on the replica. Orders arriving between the failure and the end of failover are refused (the customer sees an error).
"""
import argparse, random, sys

def simulate(mode, rate, lag_ms, rtt_ms, fail_at, detect_s, promote_s, reconnect_s, seed):
    rng = random.Random(seed)
    n = int(fail_at * rate)                      # orders that reach the primary before it fails
    acked = lost = 0
    ack_latency = []
    for i in range(n):
        t = i / rate                             # arrival time of order i
        if mode == "async":
            ack = t                              # acknowledged at once
            on_replica = t + (lag_ms / 1000.0) * rng.uniform(0.5, 1.5)
            ack_latency.append(0.0)
        else:
            on_replica = t + rtt_ms / 1000.0
            ack = on_replica                     # commit waits for the replica
            ack_latency.append(rtt_ms / 1000.0)
        if ack <= fail_at:                       # the customer saw "order saved"
            acked += 1
            if on_replica > fail_at:             # ...but the replica never got it
                lost += 1
    failover = detect_s + promote_s + reconnect_s
    refused = int(failover * rate)
    return {"MODE": mode, "ORDERS_ACKNOWLEDGED": acked, "LOST_ORDERS": lost,
            "FAILOVER_SECONDS": round(failover, 1), "ORDERS_REFUSED_DURING_FAILOVER": refused,
            "ACK_LATENCY_MS": round(1000 * (sum(ack_latency) / len(ack_latency)), 1) if ack_latency else 0.0}

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--mode", choices=["async", "sync"], default="async")
    p.add_argument("--rate", type=float, default=40.0, help="orders per second")
    p.add_argument("--lag-ms", type=float, default=250.0, help="async replication lag")
    p.add_argument("--rtt-ms", type=float, default=2.0, help="sync round trip to the standby")
    p.add_argument("--fail-at", type=float, default=10.0)
    p.add_argument("--detect-s", type=float, default=5.0)
    p.add_argument("--promote-s", type=float, default=2.0)
    p.add_argument("--reconnect-s", type=float, default=3.0)
    p.add_argument("--seed", type=int, default=7)
    p.add_argument("--out", help="write the result lines to this file")
    a = p.parse_args()
    r = simulate(a.mode, a.rate, a.lag_ms, a.rtt_ms, a.fail_at, a.detect_s, a.promote_s, a.reconnect_s, a.seed)
    r["SOURCE"] = "simulation"
    lines = ["%s=%s" % (k, v) for k, v in r.items()]
    print("\n".join(lines))
    if a.out:
        with open(a.out, "w") as f:
            f.write("\n".join(lines) + "\n")
    return 0

if __name__ == "__main__":
    sys.exit(main())
