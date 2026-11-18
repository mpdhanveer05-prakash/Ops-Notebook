#!/usr/bin/env bash
# C04-LAB11 reference solution: performs every capture in the README and fills in answers.txt from them.
#   bash solution.sh      (run setup.sh first)
# Ubuntu Server 24.04 with netlab. Uses sudo. Overwrites the capture files and answers.txt in ~/c04-lab11.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/common.sh
source "$here/files/common.sh"

topo_running || { echo "ERROR: topology $TOPO is not up; run setup.sh first" >&2; exit 1; }
mkdir -p "$WORK"
cd "$WORK"
kill_in_ns h1 h2

echo "== Part A: handshake, data and teardown on port 7000"
sudo ip netns exec h2 nc -l 7000 >"$WORK/received.txt" &
server=$!
wait_listen h2 7000
sudo ip netns exec h2 ss -tlnp "sport = :7000" | tee "$WORK/listener.txt"
cap_start h1 "$WORK/handshake.pcap" tcp port 7000
printf 'ORDER 42 flat white\n' | sudo ip netns exec h1 nc -N -w 5 "$SERVER_IP" 7000
wait "$server" || true
sudo ip netns exec h1 ss -tan state time-wait | tee "$WORK/time-wait.txt"
cap_stop "$WORK/handshake.pcap"

echo "== Part B: SYN to a closed port"
cap_start h1 "$WORK/refused.pcap" tcp port 7001
sudo ip netns exec h1 nc -vz -w 3 "$SERVER_IP" 7001 || true
cap_stop "$WORK/refused.pcap"

echo "== Part C: 2 MB through 10 ms delay and 3 % loss"
sudo ip netns exec h1 tc qdisc replace dev eth0 root netem delay 10ms loss 3%
sudo ip netns exec h2 nc -l 7002 >/dev/null &
server=$!
wait_listen h2 7002
cap_start h2 "$WORK/loss.pcap" tcp port 7002
head -c 2000000 /dev/zero | sudo ip netns exec h1 nc -N -w 15 "$SERVER_IP" 7002
wait "$server" || true
cap_stop "$WORK/loss.pcap"

echo "== Part D: throughput with and without loss"
run_iperf() { # run_iperf OUTFILE
  sudo ip netns exec h2 iperf3 -s -1 -D
  wait_listen h2 5201
  sudo ip netns exec h1 iperf3 -c "$SERVER_IP" -t 3 | tee "$1"
  sleep 0.5
}
run_iperf "$WORK/iperf-loss.txt"
sudo ip netns exec h1 tc qdisc del dev eth0 root
run_iperf "$WORK/iperf-clean.txt"

echo "== Filling in answers.txt from the captures"
f() { tshark -r "$1" -Y "$2" -T fields "${@:3}" 2>/dev/null | head -n 1; }
listener=$(sed -n 's/.*users:(("\([^"]*\)".*/\1/p' "$WORK/listener.txt" | head -n 1)
cport="" cisn=""
read -r cport cisn < <(f handshake.pcap "tcp.flags.syn==1 && tcp.flags.ack==0" -e tcp.srcport -e tcp.seq_raw) || true
sisn=$(f handshake.pcap "tcp.flags.syn==1 && tcp.flags.ack==1" -e tcp.seq_raw)
hack=$(f handshake.pcap "ip.src==$CLIENT_IP && tcp.flags.syn==0 && tcp.flags.ack==1" -e tcp.ack_raw)
plen=$(f handshake.pcap "ip.src==$CLIENT_IP && tcp.len>0" -e tcp.len)
finsrc=$(f handshake.pcap "tcp.flags.fin==1" -e ip.src)
[[ $finsrc == "$CLIENT_IP" ]] && first_fin=client || first_fin=server
rst=$(f refused.pcap "tcp.flags.reset==1" -e tcp.flags.ack)
[[ $rst == 1 || $rst == True ]] && refused=RST,ACK || refused=RST
retrans=$(tshark -r loss.pcap -Y tcp.analysis.retransmission 2>/dev/null | wc -l)

cat >"$WORK/answers.txt" <<EOF
# C04-LAB11 answers (written by solution.sh)
listener_process=$listener
client_port=$cport
client_isn=$cisn
server_isn=$sisn
handshake_ack=$hack
payload_bytes=$plen
first_fin=$first_fin
refused_flags=$refused
retransmissions=$retrans
EOF
cat "$WORK/answers.txt"
