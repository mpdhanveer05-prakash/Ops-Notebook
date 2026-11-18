#!/usr/bin/env bash
# C04-LAB11 check: compare ~/c04-lab11/answers.txt with what tshark finds in your capture files.
#   bash check.sh            check your work
#   bash check.sh --cleaned  confirm cleanup.sh removed everything
# Prints PASS/FAIL lines; exits 0 only if everything passes. Ubuntu Server 24.04; needs tshark and python3, no sudo.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/common.sh
source "$here/files/common.sh"

if [[ ${1:-} == --cleaned ]]; then
  fail=0
  if topo_running; then echo "FAIL topology $TOPO is still up"; fail=1; else echo "PASS topology $TOPO is down"; fi
  for n in h1 h2; do
    if ip netns list 2>/dev/null | awk '{print $1}' | grep -qx "$n"; then echo "FAIL namespace $n still exists"; fail=1
    else echo "PASS namespace $n is gone"; fi
  done
  if [[ -e $WORK ]]; then echo "FAIL $WORK still exists"; fail=1; else echo "PASS $WORK has been removed"; fi
  exit "$fail"
fi

command -v tshark >/dev/null || { echo "FAIL tshark is not installed (run setup.sh)"; exit 1; }

python3 - "$WORK" "$CLIENT_IP" <<'PY'
import os
import shlex
import subprocess
import sys

TSHARK = shlex.split(os.environ.get("TSHARK", "tshark"))  # override only for testing the checker itself

work, client_ip = sys.argv[1], sys.argv[2]
fails = 0


def result(ok, message):
    global fails
    print(("PASS " if ok else "FAIL ") + message)
    if not ok:
        fails += 1


def first(pcap, display_filter, *fields):
    """First matching frame's fields from tshark, as a list of strings (empty list if none)."""
    cmd = TSHARK + ["-r", pcap, "-Y", display_filter, "-T", "fields"]
    for f in fields:
        cmd += ["-e", f]
    out = subprocess.run(cmd, capture_output=True, text=True).stdout.splitlines()
    return out[0].split("\t") if out else []


def count(pcap, display_filter):
    out = subprocess.run(TSHARK + ["-r", pcap, "-Y", display_filter], capture_output=True, text=True).stdout
    return len(out.splitlines())


def truthy(v):
    return v in ("1", "True", "true")


answers = {}
path = os.path.join(work, "answers.txt")
try:
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            k, v = line.split("=", 1)
            answers[k.strip()] = v.strip()
except FileNotFoundError:
    print(f"FAIL {path} not found: run setup.sh first")
    sys.exit(1)


def answer(key):
    v = answers.get(key, "")
    if not v:
        result(False, f"{key}: no answer recorded in answers.txt")
    return v


def same(key, expected, label):
    got = answer(key)
    if got:
        result(got == str(expected), f"{key}: {label} is {expected} (you wrote {got})")


cap = {name: os.path.join(work, name + ".pcap") for name in ("handshake", "refused", "loss")}
for name, p in cap.items():
    result(os.path.isfile(p) and os.path.getsize(p) > 24, f"capture file {name}.pcap exists and contains packets")

# Part A
listener_file = os.path.join(work, "listener.txt")
got = answer("listener_process")
if os.path.isfile(listener_file):
    text = open(listener_file, encoding="utf-8").read()
    names = [seg.split('"')[1] for seg in text.split("users:((")[1:] if '"' in seg]
    if got:
        result(bool(names) and got == names[0], f"listener_process matches the owner of port 7000 in listener.txt ({names[0] if names else 'none found'})")
else:
    result(False, "listener.txt not found: save the ss -tlnp output as the README shows")

if os.path.isfile(cap["handshake"]):
    syn = first(cap["handshake"], "tcp.flags.syn==1 && tcp.flags.ack==0", "tcp.srcport", "tcp.seq_raw")
    synack = first(cap["handshake"], "tcp.flags.syn==1 && tcp.flags.ack==1", "tcp.seq_raw")
    third = first(cap["handshake"], f"ip.src=={client_ip} && tcp.flags.syn==0 && tcp.flags.ack==1", "tcp.ack_raw")
    data = first(cap["handshake"], f"ip.src=={client_ip} && tcp.len>0", "tcp.len")
    fin = first(cap["handshake"], "tcp.flags.fin==1", "ip.src")
    if len(syn) == 2 and synack and third and data and fin:
        same("client_port", syn[0], "the client's ephemeral port")
        same("client_isn", syn[1], "the raw sequence number in the SYN")
        same("server_isn", synack[0], "the raw sequence number in the SYN-ACK")
        same("handshake_ack", third[0], "the acknowledgement number in the third packet")
        result(int(third[0]) == int(synack[0]) + 1, "the third packet acknowledges the server ISN + 1")
        same("payload_bytes", data[0], "the payload length of the client's data segment")
        same("first_fin", "client" if fin[0] == client_ip else "server", "the side that sent the first FIN")
    else:
        result(False, "handshake.pcap does not contain a SYN, SYN-ACK, ACK, data and FIN for port 7000: capture again")

# Part B
if os.path.isfile(cap["refused"]):
    rst = first(cap["refused"], "tcp.flags.reset==1", "tcp.flags.reset", "tcp.flags.ack", "tcp.flags.syn")
    result(bool(rst), "refused.pcap contains the reset sent back for port 7001")
    if rst:
        want = {"RST"} | ({"ACK"} if truthy(rst[1]) else set()) | ({"SYN"} if truthy(rst[2]) else set())
        got = answer("refused_flags")
        if got:
            norm = {x.strip().upper() for x in got.replace("+", ",").split(",") if x.strip()}
            result(norm == want, f"refused_flags: the reply carries {','.join(sorted(want, reverse=True))} (you wrote {got})")

# Part C
if os.path.isfile(cap["loss"]):
    n = count(cap["loss"], "tcp.analysis.retransmission")
    result(n >= 1, f"loss.pcap shows retransmissions ({n}); if 0, netem loss was not active during the transfer")
    same("retransmissions", n, "the number of frames matching tcp.analysis.retransmission")

# Part D
def receiver_rate(fname):
    p = os.path.join(work, fname)
    if not os.path.isfile(p):
        return None
    units = {"bits/sec": 1, "Kbits/sec": 1e3, "Mbits/sec": 1e6, "Gbits/sec": 1e9}
    for line in open(p, encoding="utf-8", errors="replace"):
        if line.rstrip().endswith("receiver"):
            parts = line.split()
            for i, tok in enumerate(parts):
                if tok in units:
                    return float(parts[i - 1]) * units[tok]
    return None


clean, lossy = receiver_rate("iperf-clean.txt"), receiver_rate("iperf-loss.txt")
result(clean is not None, "iperf-clean.txt contains an iperf3 receiver line")
result(lossy is not None, "iperf-loss.txt contains an iperf3 receiver line")
if clean and lossy:
    result(clean > lossy, f"throughput without loss ({clean / 1e6:.1f} Mbit/s) is higher than with loss ({lossy / 1e6:.1f} Mbit/s)")

print("All checks passed." if not fails else f"{fails} check(s) failed.")
sys.exit(1 if fails else 0)
PY
