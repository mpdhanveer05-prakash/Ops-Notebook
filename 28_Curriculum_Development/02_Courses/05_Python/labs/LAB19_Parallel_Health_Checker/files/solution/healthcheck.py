#!/usr/bin/env python3
"""healthcheck.py: check the health of many endpoints sequentially, with threads or with asyncio.

  python healthcheck.py MODE [--base URL] [--count 200] [--concurrency 20] [--timeout 1.0] [--jitter 0.02] [--out FILE]

MODE is sequential, threads or async. A JSON summary goes to stdout (and to --out); progress goes to stderr.
Exit codes: 0 every endpoint healthy, 1 at least one unhealthy or unreachable, 2 bad input.
"""

import argparse
import asyncio
import json
import random
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed

import httpx


def url_for(base: str, n: int) -> str:
    return f"{base.rstrip('/')}/svc/{n}/healthz"


def reason_for(exc: Exception) -> str:
    """A short, stable reason for a failed check (no URLs, no internals)."""
    if isinstance(exc, httpx.TimeoutException):
        return "timeout"
    return f"error: {exc.__class__.__name__}"


def result(n: int, ok: bool, reason: str) -> dict:
    return {"n": n, "ok": ok, "reason": reason}


def check_one(client: httpx.Client, base: str, n: int, jitter: float = 0.0) -> dict:
    """Check one endpoint. Never raises: every outcome, including errors, is a result."""
    if jitter:
        time.sleep(random.uniform(0, jitter))  # spread the start so a burst does not hit the fleet at once
    try:
        r = client.get(url_for(base, n))
    except Exception as exc:  # noqa: BLE001 - one bad host must not stop the other 199
        return result(n, False, reason_for(exc))
    if r.status_code != 200:
        return result(n, False, f"http {r.status_code}")
    return result(n, True, "ok")


async def acheck_one(client: httpx.AsyncClient, base: str, n: int, jitter: float = 0.0) -> dict:
    if jitter:
        await asyncio.sleep(random.uniform(0, jitter))
    try:
        r = await client.get(url_for(base, n))
    except Exception as exc:  # noqa: BLE001
        return result(n, False, reason_for(exc))
    if r.status_code != 200:
        return result(n, False, f"http {r.status_code}")
    return result(n, True, "ok")


def progress(done: int, total: int) -> None:
    if done % 50 == 0 or done == total:
        print(f"progress: {done}/{total}", file=sys.stderr, flush=True)


def run_sequential(base, count, concurrency, timeout, jitter) -> list[dict]:
    results = []
    with httpx.Client(timeout=httpx.Timeout(timeout)) as client:
        for n in range(count):
            results.append(check_one(client, base, n, jitter))
            progress(len(results), count)
    return results


def run_threads(base, count, concurrency, timeout, jitter) -> list[dict]:
    """A pool of `concurrency` threads: the pool size is the cap on simultaneous requests."""
    results = []
    limits = httpx.Limits(max_connections=concurrency)
    with httpx.Client(timeout=httpx.Timeout(timeout), limits=limits) as client:  # httpx.Client is thread-safe
        with ThreadPoolExecutor(max_workers=concurrency) as pool:
            futures = {pool.submit(check_one, client, base, n, jitter): n for n in range(count)}
            for fut in as_completed(futures):
                try:
                    results.append(fut.result())
                except Exception as exc:  # noqa: BLE001 - a bug in check_one itself; still report it per task
                    results.append(result(futures[fut], False, f"internal error: {exc.__class__.__name__}"))
                progress(len(results), count)
    return sorted(results, key=lambda r: r["n"])


async def run_async_main(base, count, concurrency, timeout, jitter) -> list[dict]:
    sem = asyncio.Semaphore(concurrency)  # the cap: at most `concurrency` requests in flight
    limits = httpx.Limits(max_connections=concurrency, max_keepalive_connections=concurrency)
    done = 0

    async with httpx.AsyncClient(timeout=httpx.Timeout(timeout), limits=limits) as client:

        async def one(n: int) -> dict:
            nonlocal done
            async with sem:
                res = await acheck_one(client, base, n, jitter)
            done += 1
            progress(done, count)
            return res

        async with asyncio.TaskGroup() as tg:  # waits for all tasks; acheck_one never raises, so none cancels the rest
            tasks = [tg.create_task(one(n)) for n in range(count)]
    return [t.result() for t in tasks]


def run_async(base, count, concurrency, timeout, jitter) -> list[dict]:
    return asyncio.run(run_async_main(base, count, concurrency, timeout, jitter))


MODES = {"sequential": run_sequential, "threads": run_threads, "async": run_async}


def summarise(mode: str, results: list[dict], seconds: float, concurrency: int) -> dict:
    failures = [r for r in results if not r["ok"]]
    return {
        "mode": mode,
        "concurrency": 1 if mode == "sequential" else concurrency,
        "total": len(results),
        "ok": len(results) - len(failures),
        "failed": len(failures),
        "failures": [{"n": r["n"], "reason": r["reason"]} for r in failures],
        "seconds": round(seconds, 2),
    }


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(prog="healthcheck", description="Check many health endpoints.")
    p.add_argument("mode", choices=sorted(MODES))
    p.add_argument("--base", default="http://127.0.0.1:3190", help="base URL of the (mock) fleet")
    p.add_argument("--count", type=int, default=200, help="endpoints 0..count-1")
    p.add_argument("--concurrency", type=int, default=20, help="maximum simultaneous requests")
    p.add_argument("--timeout", type=float, default=1.0, help="per-request timeout in seconds")
    p.add_argument("--jitter", type=float, default=0.02, help="random start delay up to this many seconds")
    p.add_argument("--out", help="also write the JSON summary to this file")
    args = p.parse_args(argv)
    if args.count < 1 or args.concurrency < 1 or args.timeout <= 0:
        print("healthcheck: count, concurrency and timeout must be positive", file=sys.stderr)
        return 2
    start = time.perf_counter()
    results = MODES[args.mode](args.base, args.count, args.concurrency, args.timeout, args.jitter)
    summary = summarise(args.mode, results, time.perf_counter() - start, args.concurrency)
    text = json.dumps(summary, indent=2)
    print(text)
    if args.out:
        with open(args.out, "w", encoding="utf-8") as fh:
            fh.write(text + "\n")
    return 1 if summary["failed"] else 0


if __name__ == "__main__":
    sys.exit(main())
