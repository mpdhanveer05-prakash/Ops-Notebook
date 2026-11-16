#!/usr/bin/env python3
"""Validate the format of C12-LAB01 evidence.txt (key=value lines). Offline; standard library only.

Usage: validate_evidence.py evidence.txt
Prints PASS/FAIL lines and exits 1 on any failure. Live checks (does the PID exist) are done by check.sh.
"""
import re
import sys


def load(path):
    out = {}
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            line = line.rstrip("\r\n")
            if not line.strip() or line.lstrip().startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            out[k.strip()] = v.strip()
    return out


def main():
    ev = load(sys.argv[1])
    fails = 0

    def check(ok, good, bad):
        nonlocal fails
        if ok:
            print("PASS " + good)
        else:
            print("FAIL " + bad)
            fails += 1

    v = ev.get("docker_version", "")
    check(v.startswith("Docker version "), "docker_version recorded", "docker_version must be the output of docker --version")
    v = ev.get("compose_version", "")
    check(re.search(r"Compose version v?2\.", v) is not None, "Compose v2 recorded", "compose_version must be the output of docker compose version (v2.x)")
    v = ev.get("buildx_version", "")
    check("buildx" in v.lower(), "Buildx recorded", "buildx_version must be the output of docker buildx version")
    check(ev.get("http_status", "") == "200", "http_status is 200", "http_status must be 200 (curl -s -o /dev/null -w '%{http_code}' http://localhost:8080)")
    pid = ev.get("container_pid", "")
    check(pid.isdigit() and int(pid) > 1, "container_pid is a host PID", "container_pid must be an integer greater than 1 (docker inspect --format '{{.State.Pid}}' c12-lab01-web)")
    check(ev.get("container_comm", "") == "nginx", "main process is nginx", "container_comm must be the process name of that PID (ps -o comm= -p PID), expected nginx")
    check("containerd-shim" in ev.get("parent_comm", ""), "parent is a containerd shim", "parent_comm must name the parent process (ps -o comm= -p PPID), expected containerd-shim...")
    words = len(re.findall(r"\w+", ev.get("group_answer", "")))
    check(words >= 15, "group_answer has %d words" % words, "group_answer needs at least 15 words explaining why docker group membership is root-equivalent")
    check(re.search(r"root|mount|host", ev.get("group_answer", ""), re.I) is not None, "group_answer mentions root, mount or host", "group_answer should mention root and that a container can mount the host filesystem")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
