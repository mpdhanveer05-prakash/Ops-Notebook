#!/bin/sh
# Runs as PID 1 inside the hand-made container (BusyBox sh). Prints key=value lines that check.sh reads.
echo "pid1=$$"
echo "hostname=$(hostname)"
echo "motd_before=$(cat /etc/motd)"
echo "changed by the container" > /etc/motd
rm /etc/deleteme
echo "motd_after=$(cat /etc/motd)"
echo "ping_gateway=$(ping -c 1 -W 2 192.168.77.1 >/dev/null 2>&1 && echo ok || echo fail)"
echo "ps_lines=$(ps | wc -l)"
dd if=/dev/zero of=/dev/null bs=200000000 count=1 >/dev/null 2>&1
echo "hog_status=$?"
