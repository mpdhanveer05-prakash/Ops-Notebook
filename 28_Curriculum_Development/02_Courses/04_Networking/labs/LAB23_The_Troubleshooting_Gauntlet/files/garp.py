#!/usr/bin/env python3
"""C04-LAB23 helper: announce an IPv4 address with a gratuitous ARP every second, like a host that has just
been configured with it. Used by the 'dupip' fault (a technician's laptop given the load balancer's address).
It only announces while the address is really configured on the interface, as an operating system would.
Usage (inside a namespace, as root): python3 garp.py eth0 10.23.2.10
"""
import socket
import struct
import subprocess
import sys
import time

ifname, ip = sys.argv[1], sys.argv[2]
sock = socket.socket(socket.AF_PACKET, socket.SOCK_RAW)
sock.bind((ifname, 0))
mac = sock.getsockname()[4]
ipb = socket.inet_aton(ip)
# Ethernet header (broadcast, our MAC, EtherType ARP) + ARP request where sender IP = target IP (gratuitous)
frame = b"\xff" * 6 + mac + struct.pack("!H", 0x0806)
frame += struct.pack("!HHBBH", 1, 0x0800, 6, 4, 1) + mac + ipb + b"\x00" * 6 + ipb
frame += b"\x00" * (60 - len(frame))

while True:
    out = subprocess.run(["ip", "-4", "-o", "addr", "show", "dev", ifname], capture_output=True, text=True).stdout
    if f" {ip}/" in out:
        sock.send(frame)
    time.sleep(1)
