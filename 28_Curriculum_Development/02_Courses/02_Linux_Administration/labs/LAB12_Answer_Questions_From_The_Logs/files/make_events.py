#!/usr/bin/env python3
"""C02-LAB12: write a day of synthetic Brewbase journal events in journal export format.

Two boots of a server called ubu1-sim: the "previous" boot on 2026-11-09 and the "current" boot on 2026-11-10.
The events are fixed (no randomness), so every lab run has the same answers. setup.sh turns the export file into a
journal file with systemd-journal-remote; learners query it with journalctl --file.

Usage: python3 make_events.py OUTPUT.export         write the export file
       python3 make_events.py --answers             print the answer key (used to build check.sh)
"""
import sys
from datetime import datetime, timezone

MACHINE = "5e1f0c2a9b8d4e7f8a6b5c4d3e2f1a0b"
HOST = "ubu1-sim"
BOOTS = {  # boot id -> boot start (UTC)
    "a1f3c5e7092b4d6f8a1c3e5f7092b4d6": datetime(2026, 11, 9, 5, 58, 0, tzinfo=timezone.utc),
    "b2e4d6f8103c5e7a9b2d4f6a8103c5e7": datetime(2026, 11, 10, 0, 4, 0, tzinfo=timezone.utc),
}
PREV, CURR = list(BOOTS)


def ev(boot, hh, mm, ss, prio, ident, msg, **extra):
    day = BOOTS[boot].date()
    t = datetime(day.year, day.month, day.day, hh, mm, ss, tzinfo=timezone.utc)
    return dict(boot=boot, t=t, PRIORITY=str(prio), SYSLOG_IDENTIFIER=ident, MESSAGE=msg, **extra)


def kernel(boot, hh, mm, ss, prio, msg):
    return ev(boot, hh, mm, ss, prio, "kernel", msg, _TRANSPORT="kernel")


def systemd(boot, hh, mm, ss, prio, unit, msg):
    return ev(boot, hh, mm, ss, prio, "systemd", f"{unit}: {msg}", _TRANSPORT="journal", _PID="1",
              _COMM="systemd", _SYSTEMD_UNIT="init.scope", UNIT=unit)


def app(boot, hh, mm, ss, prio, unit, ident, pid, comm, msg):
    return ev(boot, hh, mm, ss, prio, ident, msg, _TRANSPORT="stdout", _PID=str(pid), _COMM=comm,
              _SYSTEMD_UNIT=unit)


def sshd(boot, hh, mm, ss, pid, msg):
    return ev(boot, hh, mm, ss, 6, "sshd", msg, _TRANSPORT="syslog", _PID=str(pid), _COMM="sshd",
              _SYSTEMD_UNIT="ssh.service")


def crash(boot, hh, mm, ss, unit, ident, pid, fatal):
    """A failing start: the program's error, then systemd's two lines."""
    return [
        app(boot, hh, mm, ss, 3, unit, ident, pid, "python3", f"{ident}: FATAL {fatal}"),
        systemd(boot, hh, mm, ss, 5, unit, "Main process exited, code=exited, status=1/FAILURE"),
        systemd(boot, hh, mm, ss, 4, unit, "Failed with result 'exit-code'."),
    ]


def events():
    e = []
    for boot in BOOTS:
        h, m = BOOTS[boot].hour, BOOTS[boot].minute
        e += [kernel(boot, h, m, 0, 5, "Linux version 6.8.0-48-generic (buildd@lcy02-amd64-010) #48-Ubuntu SMP"),
              kernel(boot, h, m, 1, 6, "Command line: BOOT_IMAGE=/vmlinuz-6.8.0-48-generic root=/dev/mapper/ubuntu--vg-ubuntu--lv ro"),
              systemd(boot, h, m, 9, 6, "multi-user.target", "Reached target multi-user.target - Multi-User System.")]
    # Previous boot (2026-11-09): orders API fails four times after a bad config push, the worker once,
    # a report process is killed by the OOM killer, and a few SSH password guesses.
    e += crash(PREV, 6, 15, 4, "brewbase-orders.service", "brewbase-orders", 1201, "ORDERS_LOG_LEVEL must be one of debug, info, warning, error, got 'verbose'")
    e += crash(PREV, 6, 15, 7, "brewbase-orders.service", "brewbase-orders", 1209, "ORDERS_LOG_LEVEL must be one of debug, info, warning, error, got 'verbose'")
    e += crash(PREV, 6, 15, 10, "brewbase-orders.service", "brewbase-orders", 1215, "ORDERS_LOG_LEVEL must be one of debug, info, warning, error, got 'verbose'")
    e += crash(PREV, 6, 15, 13, "brewbase-orders.service", "brewbase-orders", 1222, "ORDERS_LOG_LEVEL must be one of debug, info, warning, error, got 'verbose'")
    e.append(systemd(PREV, 6, 15, 13, 3, "brewbase-orders.service", "Start request repeated too quickly."))
    e.append(systemd(PREV, 6, 40, 2, 6, "brewbase-orders.service", "Started brewbase-orders.service - Brewbase orders API (C02 course stub)."))
    e += crash(PREV, 9, 2, 30, "brewbase-worker.service", "brewbase-worker", 1730, "cannot connect to queue at 127.0.0.1:5672")
    e += [
        app(PREV, 14, 0, 0, 6, "brewbase-report.service", "brewbase-report", 2211, "python3", "starting report monthly-sales (1250000 rows)"),
        app(PREV, 14, 3, 12, 4, "brewbase-report.service", "brewbase-report", 2211, "python3", "loaded 900000 rows into memory, still reading"),
        kernel(PREV, 14, 3, 40, 4, "python3 invoked oom-killer: gfp_mask=0x140cca(GFP_HIGHUSER_MOVABLE|__GFP_COMP), order=0, oom_score_adj=0"),
        kernel(PREV, 14, 3, 40, 3, "Out of memory: Killed process 2211 (python3) total-vm:2389412kB, anon-rss:1702288kB, file-rss:0kB, shmem-rss:0kB, UID:998 pgtables:3500kB oom_score_adj:0"),
        systemd(PREV, 14, 3, 41, 4, "brewbase-report.service", "A process of this unit has been killed by the OOM killer."),
    ]
    for i, (hh, mm, ss, ip) in enumerate([(21, 10, 5, "198.51.100.23"), (21, 10, 9, "198.51.100.23"),
                                          (22, 47, 31, "203.0.113.45")]):
        e.append(sshd(PREV, hh, mm, ss, 3100 + i, f"Failed password for invalid user test from {ip} port {40000 + i} ssh2"))
    # Current boot (2026-11-10): the worker fails three times (so "-b -1" matters), many SSH guesses,
    # one successful key login.
    e += crash(CURR, 0, 30, 0, "brewbase-worker.service", "brewbase-worker", 905, "cannot connect to queue at 127.0.0.1:5672")
    e += crash(CURR, 0, 30, 5, "brewbase-worker.service", "brewbase-worker", 911, "cannot connect to queue at 127.0.0.1:5672")
    e += crash(CURR, 0, 30, 10, "brewbase-worker.service", "brewbase-worker", 918, "cannot connect to queue at 127.0.0.1:5672")
    guesses = [(1, 58, 40, "198.51.100.23")] + \
              [(2, mm, ss, "203.0.113.45") for mm, ss in [(1, 2), (1, 6), (1, 11), (14, 50), (14, 55), (33, 3), (33, 9)]] + \
              [(2, 41, 17, "198.51.100.23"), (2, 41, 22, "198.51.100.23")] + \
              [(3, 5, 0, "203.0.113.45"), (4, 12, 44, "192.0.2.77")]
    for i, (hh, mm, ss, ip) in enumerate(guesses):
        user = "admin" if i % 2 else "root"
        e.append(sshd(CURR, hh, mm, ss, 4000 + i, f"Failed password for {user} from {ip} port {50000 + i} ssh2"))
    e.append(sshd(CURR, 7, 55, 12, 4100, "Accepted publickey for admin from 192.0.2.10 port 52211 ssh2: ED25519 SHA256:k3Qm"))
    e.sort(key=lambda x: (x["t"], 0))
    return e


def export(path):
    seq = 0
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        for x in events():
            seq += 1
            real = int(x["t"].timestamp() * 1_000_000) + seq   # + seq keeps entries in a strict order
            mono = int((x["t"] - BOOTS[x["boot"]]).total_seconds() * 1_000_000) + 1_000_000 + seq
            fields = {"__REALTIME_TIMESTAMP": real, "__MONOTONIC_TIMESTAMP": mono, "_BOOT_ID": x["boot"],
                      "_MACHINE_ID": MACHINE, "_HOSTNAME": HOST}
            fields.update({k: v for k, v in x.items() if k not in ("boot", "t")})
            for k, v in fields.items():
                fh.write(f"{k}={v}\n")
            fh.write("\n")


def answers():
    e = events()
    prev = [x for x in e if x["boot"] == PREV]
    fails = {}
    for x in prev:
        if x["MESSAGE"].endswith("Failed with result 'exit-code'."):
            fails[x["UNIT"]] = fails.get(x["UNIT"], 0) + 1
    t0 = datetime(2026, 11, 10, 2, 0, 0, tzinfo=timezone.utc)
    t1 = datetime(2026, 11, 10, 3, 0, 0, tzinfo=timezone.utc)
    ssh = [x for x in e if x["SYSLOG_IDENTIFIER"] == "sshd" and "Failed password" in x["MESSAGE"]]
    ips = {}
    for x in ssh:
        ip = x["MESSAGE"].split(" from ")[1].split()[0]
        ips[ip] = ips.get(ip, 0) + 1
    oom = [x for x in prev if x.get("_TRANSPORT") == "kernel" and x["MESSAGE"].startswith("Out of memory")][0]
    oom_pid = oom["MESSAGE"].split("Killed process ")[1].split()[0]
    report = [x for x in e if x.get("_PID") == oom_pid and "starting report" in x["MESSAGE"]][0]
    first_orders = min(x["t"] for x in prev if x.get("UNIT") == "brewbase-orders.service"
                       and x["MESSAGE"].endswith("Failed with result 'exit-code'."))
    return {
        "q1": max(fails, key=fails.get),
        "q2": str(len(BOOTS)),
        "q3": str(sum(1 for x in ssh if t0 <= x["t"] < t1)),
        "q4": max(ips, key=ips.get),
        "q5": oom_pid,
        "q6": report["MESSAGE"].split("report ")[1].split()[0],
        "q7": first_orders.strftime("%H:%M"),
        "q8": str(sum(1 for x in prev if int(x["PRIORITY"]) <= 3)),
    }


if __name__ == "__main__":
    if sys.argv[1:] == ["--answers"]:
        for k, v in answers().items():
            print(f"{k}={v}")
    elif len(sys.argv) == 2:
        export(sys.argv[1])
    else:
        sys.exit(__doc__)
