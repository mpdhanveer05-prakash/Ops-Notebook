#!/usr/bin/env python3
"""Offline checks for the C11-LAB02 workflow (.github/workflows/hello.yml).

Usage: python3 check_workflow.py path/to/hello.yml
Prints PASS/FAIL lines; exits non-zero when any check fails.
It also runs the `compute` step's shell script locally with a fake GITHUB_OUTPUT file,
to prove the output line has the format GitHub expects.
"""
import os
import subprocess
import sys
import tempfile

import wfcheck as w

path = sys.argv[1] if len(sys.argv) > 1 else ".github/workflows/hello.yml"
r = w.Report()
try:
    wf = w.load_workflow(path)
except Exception as exc:  # noqa: BLE001 - report any parse problem as a failed check
    r.check(False, f"workflow parses as YAML ({exc})")
    r.finish()

r.check(True, "workflow parses as YAML")
ev = w.events(wf)
r.check("push" in ev, "triggers on push")
r.check("pull_request" in ev, "triggers on pull_request")
perm = wf.get("permissions")
r.check(isinstance(perm, dict) and perm.get("contents") == "read"
        and all(v in ("read", "none") for v in perm.values()),
        "top-level permissions are read-only (contents: read)")
jobs = w.jobs(wf)
r.check(len(jobs) >= 2, "at least two jobs")
needy = [j for j, cfg in jobs.items() if cfg.get("needs")]
r.check(bool(needy), "a job depends on another with needs")
r.check(all(cfg.get("runs-on") for cfg in jobs.values()), "every job sets runs-on")
r.check(all("latest" not in str(cfg.get("runs-on")) for cfg in jobs.values()),
        "runs-on names a specific image (not *-latest)")
producer = next((j for j, cfg in jobs.items() if cfg.get("outputs")), None)
r.check(producer is not None, "one job declares outputs")
text = open(path, encoding="utf-8").read()
r.check(not w.SET_OUTPUT.search(text), "no deprecated ::set-output command")
r.check("GITHUB_OUTPUT" in text, "values are written to the GITHUB_OUTPUT file")
if needy:
    consumer_text = str(jobs[needy[0]])
    r.check("needs." in consumer_text and ".outputs." in consumer_text,
            "the second job reads needs.<job>.outputs.<name>")
bad = w.unpinned_refs(w.uses_refs(wf))
r.check(not bad, f"actions use a version, not a moving branch {bad if bad else ''}")

# Run the compute step locally
script = None
for jid, sid, run in w.run_scripts(wf):
    if sid == "compute":
        script = run
r.check(script is not None, "a step with id: compute exists")
if script:
    with tempfile.TemporaryDirectory() as tmp:
        out = os.path.join(tmp, "out")
        open(out, "w").close()
        env = dict(os.environ, GITHUB_OUTPUT=out, GITHUB_SHA="0123456789abcdef0123456789abcdef01234567")
        res = subprocess.run(["bash", "-eo", "pipefail", "-c", script], env=env, capture_output=True, text=True)
        content = open(out).read().strip()
        r.check(res.returncode == 0, "compute script runs locally")
        r.check(content.startswith("build_version=") and "+0123456" in content,
                f"compute script writes build_version=<semver>+<short sha> (got: {content!r})")
r.finish()
