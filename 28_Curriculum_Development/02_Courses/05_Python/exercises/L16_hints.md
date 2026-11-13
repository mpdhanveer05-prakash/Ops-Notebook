# C05-L16 Testing automation with pytest: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: shape of find_stuck</summary>

Keep it pure: it receives the list of orders and `now`, and returns a list of IDs. No HTTP, no clock. `datetime.fromisoformat("2026-11-12T01:30:00+00:00")` returns an aware datetime; subtracting two aware datetimes gives a `timedelta` you can compare with `timedelta(minutes=30)`.
</details>

<details>
<summary>Hint 2: building test data at exact ages</summary>

Fix `NOW = datetime(2026, 11, 12, 2, 0, tzinfo=timezone.utc)` in the test module and write a helper `order(id, age, status="PENDING")` that sets `created_at` to `(NOW - age).isoformat()`. Then parametrise over `timedelta(minutes=29, seconds=59)`, `timedelta(minutes=30)` and `timedelta(minutes=30, seconds=1)`.
</details>

<details>
<summary>Hint 3: making main testable without a real clock</summary>

Give `main` an optional `now` parameter: `def main(argv=None, now=None)` and `now = now or datetime.now(timezone.utc)`. Production passes nothing; tests pass `NOW`.
</details>

<details>
<summary>Hint 4: the CLI tests</summary>

A fixture that sets `BREWCTL_API` and `BREWCTL_TOKEN` with `monkeypatch.setenv`, then `@responses.activate` and `responses.get("http://orders.test/orders", json={"items": [...], "next_page": None})`. For the error path register `status=503`. Read the printed JSON with `capsys.readouterr().out`.
</details>

<details>
<summary>Hint 5: coverage of one module</summary>

`python -m pytest --disable-socket --cov=brewctl.stuck --cov-branch --cov-report=term-missing`. If a branch is partial, the `BrPart` column says how many; the `Missing` column shows arrows such as `14->16` for a decision that never went one way.
</details>
