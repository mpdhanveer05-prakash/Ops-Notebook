#!/usr/bin/env python3
"""C01-LAB08: take memory step by step, hold it, then give it back (written for this course).

Usage: python3 c01lab08_memory_filler.py [--mib-per-step 100] [--steps 4] [--hold 5]
For safety it refuses to take more than half of the memory Linux reports as available.
"""
import argparse
import os
import time

HERE = os.path.dirname(os.path.abspath(__file__))
MIB = 1024 * 1024


def available_mib():
    """MemAvailable from /proc/meminfo in MiB, or None when not on Linux."""
    try:
        with open("/proc/meminfo", encoding="ascii") as f:
            for line in f:
                if line.startswith("MemAvailable:"):
                    return int(line.split()[1]) // 1024   # the value is in KiB
    except OSError:
        return None
    return None


def main():
    parser = argparse.ArgumentParser(description="Fill memory in steps.")
    parser.add_argument("--mib-per-step", type=int, default=100)
    parser.add_argument("--steps", type=int, default=4)
    parser.add_argument("--hold", type=int, default=5, help="seconds to wait after each step")
    args = parser.parse_args()
    total = args.mib_per_step * args.steps
    avail = available_mib()
    if args.mib_per_step < 1 or args.steps < 1 or args.hold < 0:
        parser.error("values must be positive")
    if avail is not None and total > avail // 2:
        parser.error(f"{total} MiB is more than half of the {avail} MiB available; choose smaller values")

    pid = os.getpid()
    print(f"memory_filler: PID {pid} will take {args.steps} x {args.mib_per_step} MiB = {total} MiB")
    blocks = []
    for step in range(1, args.steps + 1):
        # Repeating a non-zero byte writes every page, so the memory is really used (resident).
        blocks.append(bytearray(b"\x5a") * (args.mib_per_step * MIB))
        print(f"memory_filler: step {step}/{args.steps}, now holding about {step * args.mib_per_step} MiB")
        time.sleep(args.hold)
    blocks.clear()
    print("memory_filler: released the memory, exiting")
    with open(os.path.join(HERE, "filler.log"), "a", encoding="utf-8") as f:
        f.write(f"finished: pid={pid} steps={args.steps} mib_per_step={args.mib_per_step}\n")


if __name__ == "__main__":
    main()
