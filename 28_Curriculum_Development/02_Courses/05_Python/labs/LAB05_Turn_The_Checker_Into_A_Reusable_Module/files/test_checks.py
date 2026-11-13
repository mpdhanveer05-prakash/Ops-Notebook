"""Tests for the learner's checks module. Usage: python3 test_checks.py WORKDIR  (prints 'functions ok')."""
import inspect
import socket
import sys
import threading

sys.path.insert(0, sys.argv[1])
import checks  # noqa: E402

for name in ("classify", "check_disk", "check_load", "check_tcp", "summarise"):
    assert callable(getattr(checks, name, None)), f"checks.{name} is missing"
    assert inspect.getdoc(getattr(checks, name)), f"checks.{name} has no docstring"

c = checks.classify
got = (c(10, 80, 90), c(80, 80, 90), c(89.9, 80, 90), c(90, 80, 90), c(99, 80, 90))
assert got == (0, 1, 1, 2, 2), f"classify thresholds gave {got}"

status, msg = checks.check_disk("/", 101, 102)
assert status == 0 and "/" in msg, f"check_disk('/', 101, 102) -> {status}, {msg}"
status, _ = checks.check_disk("/", -1, 0)
assert status == 2, "check_disk with crit=0 must be CRITICAL"

srv = socket.create_server(("127.0.0.1", 0))
port = srv.getsockname()[1]
threading.Thread(target=srv.accept, daemon=True).start()
assert checks.check_tcp("127.0.0.1", port)[0] == 0, "an open port was reported as failed"
srv.close()
assert checks.check_tcp("127.0.0.1", port, timeout=1)[0] == 2, "a closed port was reported as open"

s, m = checks.summarise([(0, "a"), (1, "b"), (0, "c")])
assert s == 1 and m.startswith("WARNING"), f"summarise -> {s}, {m}"
print("functions ok")
