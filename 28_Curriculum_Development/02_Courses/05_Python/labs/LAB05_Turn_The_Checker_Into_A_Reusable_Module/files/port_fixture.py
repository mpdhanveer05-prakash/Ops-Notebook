"""Run check_ports.py against one listening and one closed local port; print PASS/FAIL lines.

Usage: python3 port_fixture.py PATH/TO/check_ports.py
"""
import os
import socket
import subprocess
import sys
import tempfile
import threading

script = sys.argv[1]
srv = socket.create_server(("127.0.0.1", 0))
open_port = srv.getsockname()[1]
tmp = socket.create_server(("127.0.0.1", 0))
closed_port = tmp.getsockname()[1]
tmp.close()                                   # nothing listens here any more


def serve():
    while True:
        try:
            conn, _ = srv.accept()
            conn.close()
        except OSError:
            return


threading.Thread(target=serve, daemon=True).start()

with tempfile.TemporaryDirectory() as d:
    good = os.path.join(d, "open.txt")
    mixed = os.path.join(d, "mixed.txt")
    with open(good, "w", encoding="utf-8") as f:
        f.write(f"127.0.0.1:{open_port}\n")
    with open(mixed, "w", encoding="utf-8") as f:
        f.write(f"# comment line\n\n127.0.0.1:{open_port}\n127.0.0.1:{closed_port}\n")
    cwd = os.path.dirname(os.path.abspath(script))
    for label, path, want in (("open port", good, 0), ("one closed port", mixed, 2)):
        r = subprocess.run([sys.executable, script, path], cwd=cwd, capture_output=True, text=True, timeout=30)
        out = (r.stdout + r.stderr).strip()
        word = "PASS" if r.returncode == want else "FAIL"
        print(f"{word} check_ports.py with {label}: exit {r.returncode} (want {want}): {out}")
srv.close()
