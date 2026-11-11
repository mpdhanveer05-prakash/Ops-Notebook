#!/usr/bin/env python3
"""C01-LAB08: keep CPU cores busy for a while (written for this course).

The parent process starts WORKERS child processes. Each child is CPU-bound: it only counts,
never waits, so it uses as much of one core as the scheduler gives it.
Usage: python3 c01lab08_cpu_burner.py [--workers 2] [--seconds 30]
"""
import argparse
import multiprocessing
import os
import time

HERE = os.path.dirname(os.path.abspath(__file__))


def burn(seconds):
    end = time.monotonic() + seconds
    count = 0
    while time.monotonic() < end:
        count += 1


def main():
    parser = argparse.ArgumentParser(description="Keep CPU cores busy.")
    parser.add_argument("--workers", type=int, default=2, help="child processes to start (default 2)")
    parser.add_argument("--seconds", type=int, default=30, help="how long to run (default 30)")
    args = parser.parse_args()
    if not 1 <= args.workers <= 16 or not 1 <= args.seconds <= 600:
        parser.error("use 1-16 workers and 1-600 seconds")

    print(f"cpu_burner: parent PID {os.getpid()} starting {args.workers} worker process(es) for {args.seconds} s")
    children = [multiprocessing.Process(target=burn, args=(args.seconds,)) for _ in range(args.workers)]
    for child in children:
        child.start()
        print(f"cpu_burner: started child PID {child.pid} (parent {os.getpid()})")
    for child in children:
        child.join()
    print("cpu_burner: all workers finished")
    with open(os.path.join(HERE, "burner.log"), "a", encoding="utf-8") as f:
        f.write(f"finished: parent={os.getpid()} workers={args.workers} seconds={args.seconds}\n")


if __name__ == "__main__":
    main()
