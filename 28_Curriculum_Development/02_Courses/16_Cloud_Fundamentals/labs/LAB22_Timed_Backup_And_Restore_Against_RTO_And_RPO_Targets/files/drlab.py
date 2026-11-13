#!/usr/bin/env python3
"""drlab: an offline model of backups, WAL shipping, a replica and point-in-time restore for the Brewbase orders database.

Standard library only. Time inside the simulation is VIRTUAL (a day of orders takes a second to generate), but restore steps are
timed with the real clock. The "database" is SQLite, the "object store" is a folder, the "WAL" is a JSON-lines change log.
It models the logic of backup, archive and recovery; it is NOT PostgreSQL and its speeds are not PostgreSQL speeds.

  simulate --scenario volume-loss|bad-delete   generate orders, take base backups, ship the log, then cause the incident
  restore  [--to SECONDS]                       restore the newest base backup before the target and replay shipped log records
  verify   --scenario ...                       compare the restored database with the ground-truth order log and write a report
"""
import argparse, gzip, json, os, shutil, sqlite3, sys, time

STEP = 0.5            # one order every 0.5 virtual seconds (2 orders per second)
BAD_T = 9000.0        # the bad change happens here (bad-delete scenario)
BAD_NOTICED_T = 9300.0
DISASTER_T = 12599.75  # the volume is lost here (just before a shipment boundary for every interval that divides 1800 s: a hard case) (volume-loss scenario)
SHOP_DELETED = 7
NOTE = "x" * 160       # padding so the database has a realistic row size


def paths(d):
    p = {k: os.path.join(d, v) for k, v in dict(data="data", replica="replica", obj="objstore", truth="truth.jsonl",
                                                audit="audit.log", meta="sim_meta.json", sched="schedule.json", out="restored").items()}
    p["base"], p["wal"] = os.path.join(p["obj"], "base"), os.path.join(p["obj"], "wal")
    return p


def open_db(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    c = sqlite3.connect(path)
    c.execute("PRAGMA synchronous=OFF")
    c.execute("CREATE TABLE IF NOT EXISTS orders(id INTEGER PRIMARY KEY, shop INTEGER, item TEXT, amount_inr INTEGER, ts REAL, note TEXT)")
    return c


def apply(c, r):
    if r["op"] == "insert":
        c.execute("INSERT OR REPLACE INTO orders VALUES(?,?,?,?,?,?)", (r["id"], r["shop"], r["item"], r["amount"], r["t"], NOTE))
    elif r["op"] == "delete_shop":
        c.execute("DELETE FROM orders WHERE shop=?", (r["shop"],))


def cmd_simulate(a):
    p = paths(a.dir)
    sched = json.load(open(p["sched"]))
    base_every, ship_every = float(sched["base_backup_every_s"]), float(sched["wal_ship_every_s"])
    if base_every < 1 or ship_every < 1:
        sys.exit("schedule intervals must be at least 1 second")
    for k in ("data", "replica", "obj", "out"):
        shutil.rmtree(p[k], ignore_errors=True)
    for k in ("truth", "audit", "meta"):
        if os.path.exists(p[k]):
            os.remove(p[k])
    os.makedirs(p["base"]); os.makedirs(p["wal"])
    prim, repl = open_db(os.path.join(p["data"], "orders.db")), open_db(os.path.join(p["replica"], "orders.db"))
    end = BAD_NOTICED_T if a.scenario == "bad-delete" else DISASTER_T
    local, shipped_up_to, next_base, next_ship = [], 0.0, 0.0, ship_every
    truth = open(p["truth"], "w")
    bases, segs = [], 0

    def base_backup(t):
        prim.commit()
        tmp = os.path.join(p["obj"], "tmp.db")
        dst = sqlite3.connect(tmp); prim.backup(dst); dst.close()
        with open(tmp, "rb") as f, gzip.open(os.path.join(p["base"], "base_%010.1f.db.gz" % t), "wb", compresslevel=1) as g:
            shutil.copyfileobj(f, g)
        os.remove(tmp)
        bases.append(t)

    def ship(t):
        nonlocal local, segs
        due = [r for r in local if r["t"] <= t]
        if due:
            segs += 1
            with open(os.path.join(p["wal"], "seg_%010.1f_%010.1f.jsonl" % (due[0]["t"], due[-1]["t"])), "w") as f:
                f.write("".join(json.dumps(r) + "\n" for r in due))
        local = [r for r in local if r["t"] > t]

    base_backup(0.0)
    next_base = base_every
    n, t = 0, 0.0
    bad_done = False
    while True:
        t = round(t + STEP, 3)
        if t > end:
            break
        while next_base <= t:
            base_backup(next_base); next_base += base_every
        while next_ship <= t:
            ship(next_ship); next_ship += ship_every
        if a.scenario == "bad-delete" and not bad_done and t >= BAD_T:
            r = {"t": BAD_T, "op": "delete_shop", "shop": SHOP_DELETED}
            for c in (prim, repl):
                apply(c, r)
            local.append(r)
            open(p["audit"], "w").write("t=%.1f operator ran: DELETE FROM orders WHERE shop = %d   (meant to be a test-shop clean-up)\n" % (BAD_T, SHOP_DELETED))
            bad_done = True
        n += 1
        r = {"t": t, "op": "insert", "id": n, "shop": n % 12 + 1, "item": ["latte", "espresso", "flat white"][n % 3], "amount": 120 + (n % 5) * 40}
        for c in (prim, repl):
            apply(c, r)
        local.append(r)
        truth.write(json.dumps({"id": n, "t": t, "shop": r["shop"]}) + "\n")
        if n % 500 == 0:
            prim.commit(); repl.commit()
    prim.commit(); repl.commit(); truth.close()
    prim.close(); repl.close()
    meta = {"scenario": a.scenario, "orders": n, "end_t": end, "schedule": sched, "bases": len(bases), "wal_segments": segs,
            "last_ship_t": next_ship - ship_every, "unshipped_records": len(local)}
    if a.scenario == "volume-loss":
        shutil.rmtree(p["data"]); shutil.rmtree(p["replica"])  # the whole volume group is gone, replica included
        meta["disaster_t"] = DISASTER_T
        print("INCIDENT t=%.2f: the database volume and its replica are gone" % DISASTER_T)
    else:
        meta["bad_change_t"], meta["noticed_t"] = BAD_T, BAD_NOTICED_T
        print("INCIDENT: at t=%.1f someone deleted shop %d's orders; noticed at t=%.1f (see audit.log)" % (BAD_T, SHOP_DELETED, BAD_NOTICED_T))
    json.dump(meta, open(p["meta"], "w"), indent=1)
    print("simulated %d orders; %d base backups, %d shipped log segments; %d records only in the lost local log" % (n, len(bases), segs, len(local)))


def cmd_restore(a):
    p = paths(a.dir)
    target = float("inf") if a.to in (None, "inf") else float(a.to)
    t0 = time.time()
    bases = sorted((float(f[5:-6]), f) for f in os.listdir(p["base"]))
    usable = [b for b in bases if b[0] <= target]
    if not usable:
        sys.exit("no base backup at or before the target time")
    bt, bf = usable[-1]
    shutil.rmtree(p["out"], ignore_errors=True); os.makedirs(p["out"])
    db = os.path.join(p["out"], "orders.db")
    with gzip.open(os.path.join(p["base"], bf), "rb") as g, open(db, "wb") as f:
        shutil.copyfileobj(g, f)
    t1 = time.time()
    size = os.path.getsize(db)
    c = open_db(db)
    recs = 0
    for f in sorted(os.listdir(p["wal"])):
        first, last = (float(x) for x in f[4:-6].split("_"))
        if last < bt or first > target:
            continue
        for line in open(os.path.join(p["wal"], f)):
            r = json.loads(line)
            if bt <= r["t"] <= target:   # a base backup taken at time B holds every change made before B
                apply(c, r); recs += 1
    c.commit(); c.close()
    t2 = time.time()
    res = {"target_t": None if target == float("inf") else target, "base_backup_t": bt, "db_bytes": size, "records_replayed": recs,
           "seconds_fetch_base": round(t1 - t0, 4), "seconds_replay_log": round(t2 - t1, 4), "seconds_total": round(t2 - t0, 4)}
    json.dump(res, open(os.path.join(a.dir, "restore_result.json"), "w"), indent=1)
    print("restored from base %.1f + %d log records in %.3f s (base fetch %.3f s, replay %.3f s)" % (bt, recs, t2 - t0, t1 - t0, t2 - t1))


def cmd_verify(a):
    p = paths(a.dir)
    meta = json.load(open(p["meta"]))
    res = json.load(open(os.path.join(a.dir, "restore_result.json")))
    if meta["scenario"] != a.scenario:
        sys.exit("last simulation was %s, not %s" % (meta["scenario"], a.scenario))
    horizon = res["target_t"] if res["target_t"] is not None else meta["end_t"]
    truth = [json.loads(l) for l in open(p["truth"])]
    want = {r["id"] for r in truth if r["t"] <= horizon}
    c = sqlite3.connect(os.path.join(p["out"], "orders.db"))
    have = {row[0] for row in c.execute("SELECT id FROM orders")}
    last_ts = c.execute("SELECT MAX(ts) FROM orders").fetchone()[0] or 0.0
    shop7_restored = c.execute("SELECT COUNT(*) FROM orders WHERE shop=?", (SHOP_DELETED,)).fetchone()[0]
    out = {"scenario": a.scenario, "schedule": meta["schedule"], "orders_expected": len(want), "orders_missing": len(want - have),
           "last_restored_order_t": last_ts, "restore": res, "shop7_rows_in_restore": shop7_restored}
    if a.scenario == "volume-loss":
        out["measured_rpo_s"] = round(meta["disaster_t"] - last_ts, 2)
        out["orders_lost_at_disaster"] = len(want - have)
    else:
        rp = os.path.join(p["replica"], "orders.db")
        rc = sqlite3.connect(rp)
        out["shop7_rows_in_replica"] = rc.execute("SELECT COUNT(*) FROM orders WHERE shop=?", (SHOP_DELETED,)).fetchone()[0]
        out["restore_target_before_bad_change"] = horizon < meta["bad_change_t"]
    # extrapolate the restore time to a production-sized database (stated assumptions)
    mb = res["db_bytes"] / 1e6
    lab_mb_s = mb / max(res["seconds_fetch_base"], 1e-3)
    mb_s = min(lab_mb_s, 100.0) if mb >= 1.0 else 100.0   # a base backup under 1 MB (e.g. the empty one at t=0) is too small to time; use the assumed speed. Assumption: a cloud restore is network-bound at about 100 MB/s; edit in drlab.py to challenge it
    prod_gb = 50.0
    out["extrapolation"] = {"lab_db_mb": round(mb, 2), "lab_fetch_mb_per_s": round(lab_mb_s, 1), "assumed_cap_mb_per_s": 100.0,
                            "production_db_gb": prod_gb, "restore_base_minutes": round(prod_gb * 1000 / mb_s / 60, 2),
                            "replay_minutes": round(res["seconds_replay_log"] / 60, 3)}
    name = "report_%s.json" % a.scenario.replace("-", "_")
    json.dump(out, open(os.path.join(a.dir, name), "w"), indent=1)
    print(json.dumps({k: v for k, v in out.items() if k not in ("restore", "schedule")}))
    print("wrote", name)


def main():
    ap = argparse.ArgumentParser(prog="drlab")
    ap.add_argument("--dir", required=True)
    sp = ap.add_subparsers(dest="cmd", required=True)
    s = sp.add_parser("simulate"); s.add_argument("--scenario", choices=["volume-loss", "bad-delete"], required=True); s.set_defaults(f=cmd_simulate)
    s = sp.add_parser("restore"); s.add_argument("--to", default=None); s.set_defaults(f=cmd_restore)
    s = sp.add_parser("verify"); s.add_argument("--scenario", choices=["volume-loss", "bad-delete"], required=True); s.set_defaults(f=cmd_verify)
    a = ap.parse_args()
    a.f(a)


if __name__ == "__main__":
    main()
