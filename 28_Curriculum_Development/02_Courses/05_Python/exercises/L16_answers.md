# C05-L16 Testing automation with pytest: knowledge check answers

1. **c) `test_cli.py`.** Default discovery collects `test_*.py` and `*_test.py`. `cli_tests.py` and `tests_cli.py` match neither pattern; `testcli.py` lacks the underscore. You can change the patterns with `python_files` in configuration, but do not: other people expect the defaults.

2. **Line vs branch coverage.** Line coverage marks `if failed == len(ids): return 3` as covered when the `if` line ran, even if the condition was always false and `return 3` never executed (when written on two lines, the `return 3` line would show as missing; on one line it would not). Branch coverage records both outcomes of the decision: true (return 3) and false (continue). A suite that only tests successful cancels gets a partial branch, telling you the "all failed, exit 3" path is untested, which is exactly the path an alerting rule depends on.

3. **`assert 'OK' == 'WARN'`.** The left side is what the code returned (`classify(1.0, warn=1.0, crit=5.0)` gave `'OK'`), the right side is what the test expected. At exactly the warn threshold the code said OK, so the comparison is most likely `value > warn` where the requirement says "at or above" (`>=`): an off-by-one at the boundary.

4. **Exit 3 on 502, offline.**

   ```python
   import responses
   from brewctl.cli import main

   @responses.activate
   def test_orders_list_api_down(monkeypatch):
       monkeypatch.setenv("BREWCTL_TOKEN", "test-token")
       monkeypatch.setenv("BREWCTL_API", "http://orders.test")
       responses.get("http://orders.test/orders", status=502)
       assert main(["orders", "list"]) == 3
   ```

   `responses` intercepts inside `requests`, so no socket opens; run with `--disable-socket` to prove it. Note that `--api` defaults from the environment at parser build time, which happens inside `main()`, after `monkeypatch.setenv`.

5. **Patching the wrong name.** `from subprocess import run` copies a reference to the function into `inventory`'s namespace at import time. Replacing `subprocess.run` later changes the `subprocess` module's attribute but not `inventory.run`, which still points at the original. Patch where the name is looked up: `monkeypatch.setattr(inventory, "run", fake)`. Alternatively change the code to `import subprocess` and call `subprocess.run`, then patching `inventory.subprocess.run` (the same object as `subprocess.run`) works.

6. **Config fixture.**

   ```python
   @pytest.fixture
   def config_file(tmp_path, monkeypatch):
       path = tmp_path / "config.yaml"
       path.write_text("api: http://orders.test\nwarn: 1.0\ncrit: 5.0\n", encoding="utf-8")
       monkeypatch.setenv("BREWCTL_CONFIG", str(path))
       return path
   ```

   `tmp_path` gives a per-test directory and `monkeypatch.setenv` is undone after the test, so no other test sees the variable.

7. **`SocketBlockedError` in CI only.** The CI command runs with `--disable-socket` (your laptop run did not), and `test_report_upload` makes a real network call that was never mocked. On your laptop it silently reached a real server (or a local one). The plugin is right: it found a test that depends on the network and would be flaky. Mock the upload with `responses` (or `respx`), then run locally with the same flags CI uses.

8. **Priorities.** First the **retry after 503 in cancel**: it is error handling in a code path that changes orders, it is hard to try by hand, and a bug there either cancels twice or silently gives up. Second, possibly, the text table if people parse it (they should use JSON). `if __name__ == "__main__"` is a one-line launcher exercised by the console-script entry point; leave it. Coverage is a to-do list ordered by what can hurt production.
