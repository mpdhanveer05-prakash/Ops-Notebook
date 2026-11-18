#!/usr/bin/env python3
"""Small helpers for checking GitHub Actions workflow files without a network.

Used by the C11 lab check scripts. Needs PyYAML (python3 -c "import yaml").

Important detail: PyYAML follows YAML 1.1, where the bare word `on` is the boolean true.
GitHub reads the key `on:` correctly, but a Python script that does wf["on"] gets a KeyError,
because the key was turned into True. `load_workflow` repairs that so checks can use "on".
"""
import re
import sys

import yaml


def load_workflow(path):
    with open(path, encoding="utf-8") as fh:
        data = yaml.safe_load(fh)
    if not isinstance(data, dict):
        raise ValueError(f"{path}: top level is not a mapping")
    if True in data and "on" not in data:
        data["on"] = data.pop(True)
    return data


def events(wf):
    """Return the workflow's events as a dict {event_name: config_or_None}."""
    on = wf.get("on")
    if isinstance(on, str):
        return {on: None}
    if isinstance(on, list):
        return {e: None for e in on}
    if isinstance(on, dict):
        return dict(on)
    return {}


def jobs(wf):
    return wf.get("jobs") or {}


def steps(job):
    return job.get("steps") or []


def all_steps(wf):
    for jid, job in jobs(wf).items():
        for step in steps(job):
            yield jid, step


def uses_refs(wf):
    """All `uses:` values in the workflow (step-level and job-level reusable workflows)."""
    refs = []
    for jid, job in jobs(wf).items():
        if "uses" in job:
            refs.append(job["uses"])
        for step in steps(job):
            if "uses" in step:
                refs.append(step["uses"])
    return refs


def unpinned_refs(refs):
    """Return `uses:` values that point at a moving branch or have no version at all."""
    bad = []
    for ref in refs:
        if ref.startswith("./") or ref.startswith("docker://"):
            continue
        if "@" not in ref:
            bad.append(ref)
            continue
        version = ref.split("@", 1)[1]
        if version in ("main", "master", "latest", "HEAD"):
            bad.append(ref)
    return bad


def run_scripts(wf):
    for jid, step in all_steps(wf):
        if "run" in step:
            yield jid, step.get("id"), step["run"]


class Report:
    def __init__(self):
        self.failed = 0

    def check(self, ok, message):
        print(("PASS " if ok else "FAIL ") + message)
        if not ok:
            self.failed += 1
        return ok

    def finish(self):
        if self.failed:
            print(f"{self.failed} check(s) failed")
            sys.exit(1)
        print("ALL CHECKS PASSED")
        sys.exit(0)


SET_OUTPUT = re.compile(r"::set-output")
