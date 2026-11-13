#!/usr/bin/env python3
"""Tiny autoscaler for orders-api (C16-LAB20). Run from the lab directory:  python autoscaler.py

The plumbing is done: it reads the load balancer's metrics, starts and stops replicas, edits lb.json and logs
every change to autoscaler.log. REFERENCE SOLUTION (the starter has these TODOs left open).
"""
import json, os, sys, time
from urllib import request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import minicloud as mc

BASE = os.path.dirname(os.path.abspath(__file__))
LB_STATUS = "http://127.0.0.1:18000/lb/status"
CLUSTER = os.path.join(BASE, "cluster.json")
LB_CONFIG = os.path.join(BASE, "lb.json")

MIN_REPLICAS = 2          # never go below this (the capacity floor)
MAX_REPLICAS = 6          # never go above this (the cost ceiling)
INTERVAL_S = 2            # how often the loop looks at the metric
SCALE_OUT_MS = 200
SCALE_IN_MS = 160
COOLDOWN_OUT_S = 5
STEP_BIG_MS = 800
IDLE_RATE_PER_REPLICA = 4.0   # requests/s/replica; one replica handles about 10/s here
COOLDOWN_IN_S = 6


def decide(current, avg_ms, requests, now, last_change):
    """Return the desired number of replicas.

    current      replicas in rotation now
    avg_ms       average request latency at the load balancer over its last 5 seconds (0.0 if no requests)
    requests     number of requests in that window
    now          time.time()
    last_change  time.time() of the last scale action (0 if none yet)

    Rules to implement: scale out by one above SCALE_OUT_MS, scale in by one below SCALE_IN_MS, respect the
    cooldowns, and stay between MIN_REPLICAS and MAX_REPLICAS. Return `current` to do nothing.
    """
    per_replica_rate = (requests / 5.0) / max(1, current)   # requests per second per replica, over the 5 s window
    if now - last_change >= COOLDOWN_OUT_S:
        if avg_ms > STEP_BIG_MS:
            return min(MAX_REPLICAS, current + 2)   # step policy: a big breach adds two
        if avg_ms > SCALE_OUT_MS:
            return min(MAX_REPLICAS, current + 1)
    # Scale in only when latency is low AND each replica is lightly used: low latency right after a scale-out
    # reflects the extra capacity, not a lack of load, and removing it again is what causes flapping.
    if now - last_change >= COOLDOWN_IN_S and avg_ms < SCALE_IN_MS and per_replica_rate < IDLE_RATE_PER_REPLICA:
        return max(MIN_REPLICAS, current - 1)
    return current


# ----------------------------------------------------------------------------- plumbing (no changes needed)
def lb_status():
    with request.urlopen(LB_STATUS, timeout=2) as r:
        return json.load(r)


def read_lb():
    with open(LB_CONFIG, encoding="utf-8") as f:
        return json.load(f)


def write_lb(cfg):
    tmp = LB_CONFIG + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(cfg, f, indent=1)
    os.replace(tmp, LB_CONFIG)  # atomic: the load balancer never sees half a file


def replica_names(cfg):
    return sorted((b["name"] for b in cfg["backends"]), key=lambda n: int(n.split("-")[1]))


def add_replica(cfg):
    names = replica_names(cfg)
    i = 1
    while "api-%d" % i in names:
        i += 1
    name, port = "api-%d" % i, 18000 + i
    w = BASE.replace("\\", "/")
    mc.spawn(BASE, name, ["api", "--port", port, "--zone", "A", "--cluster", CLUSTER, "--log", w + "/logs/%s.jsonl" % name,
                          "--capacity", 1, "--work-ms", 100])
    if not mc.wait_port(port, 10):
        raise RuntimeError("%s did not start" % name)
    cfg["backends"].append({"name": name, "url": "http://127.0.0.1:%d" % port, "zone": "A"})
    write_lb(cfg)  # the load balancer adds it to rotation after its healthy-threshold probes (warm-up)


def remove_replica(cfg):
    name = replica_names(cfg)[-1]
    cfg["backends"] = [b for b in cfg["backends"] if b["name"] != name]
    write_lb(cfg)       # 1. stop sending new requests
    time.sleep(1.5)     # 2. let in-flight requests drain
    mc.stop(BASE, name)  # 3. stop the process


def log_event(event):
    with open(os.path.join(BASE, "autoscaler.log"), "a", encoding="utf-8") as f:
        f.write(json.dumps(event) + "\n")


def main():
    last_change = 0.0
    start = time.time()
    while not os.path.exists(os.path.join(BASE, "stop")) and time.time() - start < 600:
        try:
            st = lb_status()
            cfg = read_lb()
            current = len(cfg["backends"])
            avg, reqs = st["avg_ms"], st["requests"]
            want = max(MIN_REPLICAS, min(MAX_REPLICAS, decide(current, avg, reqs, time.time(), last_change)))
            if want != current:
                for _ in range(abs(want - current)):
                    cfg = read_lb()
                    (add_replica if want > current else remove_replica)(cfg)
                last_change = time.time()
                log_event({"ts": round(last_change, 2), "event": "scale", "from": current, "to": want, "avg_ms": avg, "requests": reqs})
                print("scaled %d -> %d (avg %.0f ms over %d requests)" % (current, want, avg, reqs), flush=True)
            else:
                log_event({"ts": round(time.time(), 2), "event": "sample", "replicas": current, "avg_ms": avg, "requests": reqs})
        except Exception as e:  # keep the loop alive: a failed scrape must not stop the autoscaler
            print("loop error: %s" % e, flush=True)
        time.sleep(INTERVAL_S)


if __name__ == "__main__":
    main()
