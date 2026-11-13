# C05-L22 Putting it together: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the exposition format</summary>

Each metric has an optional `# HELP name text` line, a `# TYPE name gauge` line and then one sample per line: `name{label="value"} number`. A gauge is a value that can go up and down, which fits "1 when ok, 0 when failing". The file must end with a newline.
</details>

<details>
<summary>Hint 2: keep render pure</summary>

`render(results, now)` takes the list of `Result`s and a Unix timestamp and returns a string; it opens no files and reads no clock (pass `now` in, with `None` meaning "ask the clock" only at the outermost call). Then the format is testable with a plain `assert ... in text`.
</details>

<details>
<summary>Hint 3: atomic write</summary>

`fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=path.name + ".")`, write through `os.fdopen(fd, "w")`, then `os.replace(tmp, path)`. Wrap it in `try/except BaseException` and `Path(tmp).unlink(missing_ok=True)` before re-raising, so a failure leaves nothing behind. The temporary file must be in the same directory as the target, or the rename may not be atomic.
</details>

<details>
<summary>Hint 4: escaping label values</summary>

Replace the backslash first, then the double quote, then the newline: `value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")`. Order matters: if you escape quotes first and backslashes second, you double-escape the backslashes you just added. Test with a check name that contains a quote.
</details>

<details>
<summary>Hint 5: wiring and the exit code</summary>

Add the option to the `run` sub-parser only. Check `os.access(path.parent, os.W_OK)` inside the same `try` that catches `ConfigError`, before running any check. Write the file after `emit(...)` and before alerting, and do not touch the line that computes the exit code.
</details>

<details>
<summary>Hint 6: testing the CLI offline</summary>

Write a tiny TOML config in `tmp_path` with one service, register `responses.get(url, status=503)` for it and for `/orders`, set `BREWOPS_TOKEN` and `BREWOPS_API_URL` with `monkeypatch.setenv`, call `main([...], now=NOW)` and read the `.prom` file. Remember `BREWOPS_WEBHOOK_URL` is unset in tests, so no alert is attempted.
</details>
