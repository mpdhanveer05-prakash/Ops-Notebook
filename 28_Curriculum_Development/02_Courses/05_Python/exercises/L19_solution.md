# C05-L19 Concurrency for operations tasks: reference solution

Verified on 2026-11-13 with CPython 3.13.17, httpx 0.28.1 and pytest 9.2.0, applied to the LAB19 `solution/healthcheck.py` and the mock fleet.

## 1. The limiter

Add to `healthcheck.py` (and `import threading`):

```python
class RateLimiter:
    """Allow at most `rps` request starts per second across all workers (0 means unlimited).

    Every caller reserves the next free time slot under a lock and then sleeps until its slot arrives.
    """

    def __init__(self, rps: float, clock=time.monotonic):
        self.interval = 1.0 / rps if rps > 0 else 0.0
        self._clock = clock  # injectable, so tests can use a fake clock
        self._next = clock()
        self._lock = threading.Lock()

    def reserve(self) -> float:
        """Return how many seconds the caller must wait before it may start."""
        if not self.interval:
            return 0.0
        with self._lock:
            now = self._clock()
            slot = max(now, self._next)
            self._next = slot + self.interval
            return slot - now

    def wait(self) -> None:
        delay = self.reserve()
        if delay > 0:
            time.sleep(delay)

    async def await_slot(self) -> None:
        delay = self.reserve()
        if delay > 0:
            await asyncio.sleep(delay)

LIMITER = RateLimiter(0)  # replaced in main() from --max-rps
```

Why it works: `reserve()` hands out consecutive time slots under a lock and returns how long the caller must wait; the *sleep* happens outside the lock, so waiting workers do not block each other from reserving. The limiter is shared by threads (the lock) and by coroutines (`await_slot` uses `asyncio.sleep`, so the event loop is never blocked). Idle time is not banked: after a pause, the next caller starts immediately and the following ones are spaced again, so there is no burst.

## 2. Using it

```python
# first line of check_one (threads and sequential):
    LIMITER.wait()
# first line of acheck_one (asyncio):
    await LIMITER.await_slot()
# in main(), after parsing the arguments (and `global LIMITER`):
    LIMITER = RateLimiter(args.max_rps)
# new option:
    p.add_argument("--max-rps", type=float, default=0, help="at most this many request starts per second (0 = unlimited)")
# in summarise(): add "max_rps": max_rps to the returned dictionary (pass args.max_rps in)
```

## 3. The unit test (no network, fake clock)

```python
import pytest
from hc_rps import RateLimiter


def test_five_reservations_are_a_tenth_of_a_second_apart():
    limiter = RateLimiter(10, clock=lambda: 100.0)          # a clock that never advances
    waits = [limiter.reserve() for _ in range(5)]
    assert waits == pytest.approx([0.0, 0.1, 0.2, 0.3, 0.4])


def test_zero_means_unlimited():
    limiter = RateLimiter(0, clock=lambda: 0.0)
    assert [limiter.reserve() for _ in range(3)] == [0.0, 0.0, 0.0]


def test_idle_time_is_not_banked():
    now = [0.0]
    limiter = RateLimiter(10, clock=lambda: now[0])
    assert limiter.reserve() == 0.0
    now[0] = 5.0                                              # a long pause
    assert limiter.reserve() == 0.0                           # no burst of "saved up" slots
    assert limiter.reserve() == pytest.approx(0.1)
```

## 4. Observed results

Against the mock fleet (cap 20, timeout 1 s, 200 endpoints):

```text
threads --max-rps 100   182 ok  18 failed  2.88 s
threads --max-rps 50    182 ok  18 failed  4.58 s
async   --max-rps 100   182 ok  18 failed  2.95 s
async   --max-rps 50    182 ok  18 failed  4.65 s
```

200 starts at 50 per second cannot finish before 199 / 50 = 3.98 s, and at 100 per second not before 1.99 s; the measured times are above those bounds. The failures are the same 18 endpoints. The mock's `/_stats` shows `max_in_flight` of at most 20.

## Marking notes

- **Limiter correctness (30 %):** slots are reserved under a lock, the sleep is outside the lock, idle time is not banked, 0 disables it.
- **Both modes (20 %):** threads use `time.sleep`, asyncio uses `asyncio.sleep` (a `time.sleep` inside a coroutine fails the criterion: it freezes the loop and the concurrency collapses).
- **Behaviour (20 %):** minimum wall times met, identical failure set, cap respected.
- **Test (20 %):** fake clock, no real sleeping, asserts the 0.1 s spacing.
- **Summary field and CLI (10 %):** `max_rps` in the JSON; `--help` documents the option.
- Common errors: rate-limiting completions instead of starts; one `time.sleep(1/rps)` per task without sharing a schedule (which does nothing when 20 workers sleep in parallel); sleeping while holding the lock (which turns the pool into a sequential loop); a limiter created per task.
