#!/usr/bin/env bash
# C04-LAB01 check: grade answers.txt against facts read from the capture itself (no answer key in this file).
set -euo pipefail
work="${LAB_WORKDIR:-$HOME/c04-lab01}"
sheet="$work/answers.txt"
fail=0
[[ -f "$sheet" && -f "$work/brewbase-menu.pcap" ]] || { echo "FAIL work folder $work is incomplete (run setup.sh)"; exit 1; }

facts=$(python3 "$work/read_capture.py" "$work/brewbase-menu.pcap" --facts)
fact() { printf '%s\n' "$facts" | sed -n "s/^$1=//p"; }
answer() { sed -n "s/^$1=//p" "$sheet" | tr -d '[:space:]' | tr 'A-F' 'a-f'; }

if [[ "$(fact all_checksums_ok)" == "True" ]]; then echo "PASS capture file is intact (all checksums valid)"; else echo "FAIL capture file is damaged"; fail=1; fi

grade() {  # grade QUESTION FACT DESCRIPTION
  local got want
  got=$(answer "$1"); want=$(fact "$2")
  if [[ -z "$got" ]]; then
    echo "FAIL $1: no answer yet ($3)"; fail=1
  elif [[ "$got" == "$want" ]]; then
    echo "PASS $1 ($3)"
  else
    echo "FAIL $1: '$got' is not right ($3)"; fail=1
  fi
}
grade q1_client_mac client_mac "source MAC of the HTTP request frame"
grade q2_destination_mac_of_request gateway_mac "destination MAC of the HTTP request frame"
grade q3_client_ip client_ip "source IP of the request"
grade q4_server_ip server_ip "destination IP of the request"
grade q5_client_port client_port "client's source port"
grade q6_server_port server_port "server's port"
grade q7_request_ttl client_ttl "TTL in the request frame"
grade q8_hops_from_server server_hops "64 minus the TTL of the server's packets"
grade q9_http_status http_status "status code in the response"
grade q10_http_bytes_in_request_frame request_http_bytes "TCP payload length of the request frame"

exit "$fail"
