# C05-L19 Concurrency for operations tasks: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: what to limit</summary>

Limit request *starts* per second, not completions and not concurrency. With `--max-rps 50` the starts must be at least 20 ms apart in total, no matter how many workers there are. 200 starts therefore need at least 199 x 0.02 = 3.98 s, which gives the lower bound in the acceptance criteria.
</details>

<details>
<summary>Hint 2: a schedule shared by all workers</summary>

Keep one number: the earliest time the next request may start (`next_slot`). A worker takes the later of "now" and `next_slot` as its own start time, then moves `next_slot` forward by `1 / rps`. The worker sleeps for `its_slot - now`. Taking the slot must be atomic, so wrap those two steps in a `threading.Lock`.
</details>

<details>
<summary>Hint 3: where the sleep goes</summary>

Never sleep while holding the lock; otherwise only one worker can even reserve a slot and your pool behaves like a sequential loop. Reserve under the lock, release it, then sleep. In the `asyncio` mode use `await asyncio.sleep(delay)`, never `time.sleep`.
</details>

<details>
<summary>Hint 4: making it testable</summary>

Give the class a `clock` parameter that defaults to `time.monotonic`, and put the "how long must the caller wait" logic in a method that only reads the clock and returns a number (`reserve()`). A test can then pass `clock=lambda: 100.0` and check that five calls return `0.0, 0.1, 0.2, 0.3, 0.4` (use `pytest.approx` for floats), without any sleeping.
</details>

<details>
<summary>Hint 5: wiring it in</summary>

A module-level `LIMITER` that `main()` replaces after parsing `--max-rps` keeps the changes to `check_one` and `acheck_one` to one line each: call `LIMITER.wait()` or `await LIMITER.await_slot()` before the request. Remember `global LIMITER` in `main()`. Check with the mock's `/_stats` that `max_in_flight` is still at most the cap.
</details>

<details>
<summary>Hint 6: checking the timing</summary>

`python healthcheck.py threads --max-rps 50 --out out.json` and read `seconds` in the JSON. If it is much lower than 3.98, the limiter is not shared (each worker has its own schedule) or sleeps are too short. If it is far higher, check that you did not sleep inside the lock.
</details>
