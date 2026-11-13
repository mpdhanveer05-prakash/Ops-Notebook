"""Brewbase flow simulator for C10-LAB04. Python 3 standard library only.

Model: a team must deliver N small changes (default 48) through four stages in order:
develop -> review -> test -> deploy. Each stage has ONE worker (one change, or one batch, at a time).
Base times per change in working days: develop 1.0, review 0.5, test 1.5, deploy 0.5 (test is the bottleneck).
Each change gets a seeded random multiplier between 0.6 and 1.4 per stage, so runs are repeatable.
A batch of B changes moves through each stage together: its stage time is the sum of its changes' times plus a
fixed per-batch overhead (hand-off, set-up, release ceremony) of --overhead days per stage.
The WIP limit is the largest number of CHANGES allowed in progress at once (a batch occupies B slots).
All changes wait in the backlog at day 0; a batch is admitted when enough WIP slots are free.
Lead time of a change = day its batch is delivered minus day its batch was admitted.

Usage: python sim.py --wip 6 --batch 1 [--changes 48] [--overhead 0.1] [--seed 7] [--csv]
"""
import argparse
import random

BASE = [1.0, 0.5, 1.5, 0.5]
STAGES = ["develop", "review", "test", "deploy"]


def simulate(wip, batch, changes=48, overhead=0.1, seed=7):
    if batch < 1 or wip < batch:
        raise ValueError("need 1 <= batch <= wip")
    rng = random.Random(seed)
    # times[change][stage], drawn in a fixed order so every run of a given seed sees the same changes
    times = [[BASE[s] * rng.uniform(0.6, 1.4) for s in range(4)] for _ in range(changes)]
    batches = [list(range(i, min(i + batch, changes))) for i in range(0, changes, batch)]
    free_at = [0.0] * 4          # time each stage's worker becomes free
    admitted = {}                # batch index -> admit time
    delivered = {}               # batch index -> delivery time
    in_progress = []             # (finish_time, batch_index, size) for batches not yet delivered
    now, nxt = 0.0, 0
    while nxt < len(batches) or in_progress:
        # admit as many batches as the WIP limit allows at 'now'
        while nxt < len(batches) and sum(sz for _, _, sz in in_progress) + len(batches[nxt]) <= wip:
            members = batches[nxt]
            t = now
            admitted[nxt] = now
            for s in range(4):
                start = max(t, free_at[s])
                dur = sum(times[c][s] for c in members) + overhead
                t = start + dur
                free_at[s] = t
            in_progress.append((t, nxt, len(members)))
            delivered[nxt] = t
            nxt += 1
        if not in_progress:
            break
        in_progress.sort()
        now = in_progress[0][0]
        in_progress = [b for b in in_progress if b[0] > now]
    makespan = max(delivered.values())
    lead = [delivered[b] - admitted[b] for b, members in enumerate(batches) for _ in members]
    avg_lead = sum(lead) / len(lead)
    throughput = changes / makespan
    # average WIP = area under the WIP curve divided by elapsed time, summed batch by batch
    avg_wip = sum(len(m) * (delivered[b] - admitted[b]) for b, m in enumerate(batches)) / makespan
    return {"wip": wip, "batch": batch, "throughput": throughput, "lead_time": avg_lead,
            "avg_wip": avg_wip, "little": throughput * avg_lead, "days": makespan}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--wip", type=int, required=True)
    ap.add_argument("--batch", type=int, default=1)
    ap.add_argument("--changes", type=int, default=48)
    ap.add_argument("--overhead", type=float, default=0.1)
    ap.add_argument("--seed", type=int, default=7)
    ap.add_argument("--csv", action="store_true", help="print one CSV line: wip,batch,throughput,lead_time")
    a = ap.parse_args()
    r = simulate(a.wip, a.batch, a.changes, a.overhead, a.seed)
    if a.csv:
        print(f"{r['wip']},{r['batch']},{r['throughput']:.3f},{r['lead_time']:.2f}")
        return
    print(f"WIP limit {r['wip']} changes, batch size {r['batch']}, {a.changes} changes, seed {a.seed}")
    print(f"  all delivered after   {r['days']:.1f} days")
    print(f"  throughput            {r['throughput']:.3f} changes per day")
    print(f"  average lead time     {r['lead_time']:.2f} days per change")
    print(f"  average WIP           {r['avg_wip']:.2f} changes")
    print(f"  throughput x lead time {r['little']:.2f}  (Little's law: equals average WIP)")


if __name__ == "__main__":
    main()
