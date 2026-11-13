# C05-L22 Putting it together: knowledge check answers

1. **b) return `Result("kitchen-worker", False, "unreachable: ConnectionError")`.** An unreachable service is the very thing `health` exists to find, so it is data, not an error: raising (a) would crash the whole run and hide the other services' results; reporting success (c) is a false green; exiting 2 (d) claims that *brewops* is misconfigured when Brewbase is the problem. Exit 2 is reserved for configuration errors.

2. **A clock parameter.** If `find_stuck` called `datetime.now()` inside, its answer would depend on when the test runs: a test for "exactly 30 minutes old" would need orders created relative to the real clock and would race with the passing seconds, or you would have to patch the clock globally. With `now` passed in, a test says "it is 02:00" and builds orders at `NOW - 29:59`, `NOW - 30:00` and `NOW - 30:01`; boundary behaviour is exact and repeatable. The same function also becomes reusable (re-evaluate "what was stuck at 02:00?") and the one place that reads the real clock is `main()`.

3. **Messages sent.** The check fails continuously for three hours. The first failing run announces it (message 1 at t = 0); with `repeat_minutes = 60` and runs every 5 minutes the next messages go out at the first run at or after 60 minutes (t = 60 min, message 2) and 120 minutes (message 3); a fourth would follow at 180 minutes if the outage lasts that long. So three or four messages over three hours, not 36. If the webhook was unreachable for the first two hours, the alert is **not marked as sent**, so every run retries; the first successful delivery is at about t = 120 min (message 1), and the next reminder is due 60 minutes after that. Only the transition rule plus "mark sent only after delivery" gives this behaviour.

4. **Exit 2 is a brewops/configuration problem, not a Brewbase problem.** The log file path in the config or command line does not exist, so the maintainer or whoever deployed the timer has to look (wrong path, rotated log, missing mount), not the orders team. Exit 1 would mean "a check failed" and send people looking at Brewbase. Distinct codes let a wrapper (systemd, a Bash script in P02) route the alert to the right owner.

5. **Design note answer (three sentences).** I would agree if the tool had to probe hundreds of endpoints or hold many slow connections open, because `asyncio` avoids a thread per request and scales further. For four probes, a `ThreadPoolExecutor` already turns four sequential waits into one, uses the `requests` library the team knows, and keeps tracebacks and tests ordinary. Rewriting for `asyncio` would add a second programming model and a new dependency for no measurable gain, so revisit it if the service list grows by an order of magnitude.

6. **Precedence test.**

   ```python
   def test_state_file_precedence(tmp_path):
       f = tmp_path / "c.toml"
       f.write_text('state_file = "a.json"\n', encoding="utf-8")
       assert load_config(f, {"BREWOPS_STATE": "/tmp/b.json"}).state_file == Path("/tmp/b.json")  # env wins
       assert load_config(f, {}).state_file == Path("a.json")                                      # file next
       assert load_config(None, {}).state_file == Path("brewops-state.json")                       # default last
   ```

   Environment beats file beats default.

7. **Wheel missing a module.** Likely causes: `[tool.hatch.build.targets.wheel] packages = ["src/brewops"]` is missing or points at the wrong path, so hatchling did not package the `src` layout; or the module is excluded by an `exclude` setting or was never added to Git while the build only includes tracked files (check `.gitignore` and your backend's rules). The tests passed because the editable install pointed at the source tree. Inspect the wheel with `python -m zipfile -l dist/brewops-0.1.0-py3-none-any.whl`: a correct wheel lists `brewops/stuck.py` and the other modules.

8. **File vs environment.** In `brewops.toml`: the stuck threshold (30 minutes) and the list of services, because they are non-secret settings you want reviewed in version control; the staging base URL can live in the file or be set by `BREWOPS_API_URL` for that deployment (the environment overrides the file). Only in the environment: the API token and the chat webhook URL, because they are credentials (a webhook URL lets anyone post to your channel) and must never be committed or appear in a config file. The rule: **non-secret and shared goes in the file; secret or per-deployment goes in the environment.**
