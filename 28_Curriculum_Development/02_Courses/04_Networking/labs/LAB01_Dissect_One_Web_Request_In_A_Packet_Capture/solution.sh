#!/usr/bin/env bash
# C04-LAB01 reference solution: the answers a learner reads from Wireshark, written into the sheet.
set -euo pipefail
work="${LAB_WORKDIR:-$HOME/c04-lab01}"
[[ -d "$work" ]] || { echo "run setup.sh first"; exit 1; }
cat >"$work/answers.txt" <<'ANS'
# C04-LAB01 answer sheet (reference answers)
q1_client_mac=52:54:00:c4:01:25
q2_destination_mac_of_request=02:c4:01:00:00:01
q3_client_ip=10.1.0.25
q4_server_ip=203.0.113.80
q5_client_port=50312
q6_server_port=80
q7_request_ttl=64
q8_hops_from_server=12
q9_http_status=200
q10_http_bytes_in_request_frame=85
ANS
echo "answers written to $work/answers.txt"
