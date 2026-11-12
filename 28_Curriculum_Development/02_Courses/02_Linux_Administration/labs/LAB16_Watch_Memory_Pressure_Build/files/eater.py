#!/usr/bin/env python3
"""memory-eater for C02-LAB16: allocate memory in steps and really use it, printing progress.

Usage: python3 eater.py [--target MiB] [--step MiB] [--interval seconds] [--hold seconds]
  --target    stop allocating at this many MiB (default 4096)
  --step      MiB per step (default 50)
  --interval  pause between steps (default 0.5)
  --hold      after reaching the target, keep the memory this many seconds (default 30)

Each step creates a bytearray filled with non-zero bytes, so every page is touched and counts in RSS
(an allocation that is never written may not use physical memory at all). Progress lines go to standard
output, which systemd sends to the journal when the eater runs as a unit.
"""
import argparse
import time


def vm_rss_mib():
    try:
        with open("/proc/self/status", encoding="ascii") as fh:
            for line in fh:
                if line.startswith("VmRSS:"):
                    return int(line.split()[1]) // 1024
    except OSError:
        pass
    return -1          # not Linux


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--target", type=int, default=4096)
    ap.add_argument("--step", type=int, default=50)
    ap.add_argument("--interval", type=float, default=0.5)
    ap.add_argument("--hold", type=float, default=30)
    a = ap.parse_args()
    blocks = []
    while len(blocks) * a.step < a.target:
        blocks.append(bytearray(b"\x01") * (a.step * 1024 * 1024))
        print(f"eater: allocated {len(blocks) * a.step} MiB, VmRSS {vm_rss_mib()} MiB", flush=True)
        time.sleep(a.interval)
    print(f"eater: reached {a.target} MiB, holding for {a.hold:g} s", flush=True)
    time.sleep(a.hold)
    print("eater: done", flush=True)


if __name__ == "__main__":
    main()
