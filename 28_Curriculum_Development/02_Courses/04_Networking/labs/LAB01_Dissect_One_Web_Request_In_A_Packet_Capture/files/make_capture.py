#!/usr/bin/env python3
"""Build brewbase-menu.pcap: one DNS lookup and one plain-HTTP request, as seen on the client's LAN.

Written for C04-LAB01. Uses only the Python standard library, so the capture can be rebuilt anywhere:
    python3 make_capture.py            # writes brewbase-menu.pcap next to this script

Addresses follow the C04 address plan: the client LAN is 10.1.0.0/24 (lesson 1 range) and the web
server sits in the documentation range 203.0.113.0/24 that the course uses for "the public internet".
MAC addresses are locally administered (second-lowest bit of the first byte set), so they belong to no vendor.
"""
import os
import struct

CLIENT_MAC = bytes.fromhex("525400c40125")
ROUTER_MAC = bytes.fromhex("02c401000001")
CLIENT_IP = bytes([10, 1, 0, 25])
ROUTER_IP = bytes([10, 1, 0, 1])          # the home router is also the DNS resolver
SERVER_IP = bytes([203, 0, 113, 80])
CLIENT_DNS_PORT, CLIENT_TCP_PORT = 41873, 50312
START = 1793610900                      # 2026-11-02 09:15:00 UTC (seconds since 1970)

HTTP_BODY = (b'{"items":[{"id":1,"name":"Flat white","price":3.20},'
             b'{"id":2,"name":"Masala chai","price":2.80}]}')
HTTP_REQUEST = (b"GET /menu HTTP/1.1\r\n"
                b"Host: shop.brewbase.test\r\n"
                b"User-Agent: curl/8.5.0\r\n"
                b"Accept: */*\r\n\r\n")
HTTP_RESPONSE = (b"HTTP/1.1 200 OK\r\n"
                 b"Server: nginx\r\n"
                 b"Date: Mon, 02 Nov 2026 09:15:00 GMT\r\n"
                 b"Content-Type: application/json\r\n"
                 b"Content-Length: " + str(len(HTTP_BODY)).encode() + b"\r\n\r\n" + HTTP_BODY)


def checksum(data: bytes) -> int:
    """The Internet checksum: one's-complement sum of 16-bit words."""
    if len(data) % 2:
        data += b"\0"
    total = sum(struct.unpack(f"!{len(data) // 2}H", data))
    while total >> 16:
        total = (total & 0xFFFF) + (total >> 16)
    return ~total & 0xFFFF


def ipv4(src, dst, proto, payload, ttl, ident):
    header = struct.pack("!BBHHHBBH4s4s", 0x45, 0, 20 + len(payload), ident, 0x4000, ttl, proto, 0, src, dst)
    header = header[:10] + struct.pack("!H", checksum(header)) + header[12:]
    return header + payload


def udp(src_ip, dst_ip, sport, dport, data):
    seg = struct.pack("!HHHH", sport, dport, 8 + len(data), 0) + data
    pseudo = src_ip + dst_ip + struct.pack("!BBH", 0, 17, len(seg))
    return seg[:6] + struct.pack("!H", checksum(pseudo + seg)) + seg[8:]


def tcp(src_ip, dst_ip, sport, dport, seq, ack, flags, window, data=b"", options=b""):
    offset = (20 + len(options)) // 4
    seg = struct.pack("!HHIIBBHHH", sport, dport, seq, ack, offset << 4, flags, window, 0, 0) + options + data
    pseudo = src_ip + dst_ip + struct.pack("!BBH", 0, 6, len(seg))
    return seg[:16] + struct.pack("!H", checksum(pseudo + seg)) + seg[18:]


def ethernet(dst, src, payload):
    return dst + src + struct.pack("!H", 0x0800) + payload


def dns_name(name):
    return b"".join(bytes([len(p)]) + p.encode() for p in name.split(".")) + b"\0"


FIN, SYN, PSH, ACK = 0x01, 0x02, 0x08, 0x10
SYN_OPTS = bytes.fromhex("020405b4") + bytes.fromhex("01010402") + bytes.fromhex("01030307")  # MSS 1460, NOP NOP SACK-permitted, NOP window scale 7
C_ISN, S_ISN = 2841104001, 913000201


def frames():
    q = struct.pack("!HHHHHH", 0x5c1e, 0x0100, 1, 0, 0, 0) + dns_name("shop.brewbase.test") + struct.pack("!HH", 1, 1)
    r = (struct.pack("!HHHHHH", 0x5c1e, 0x8180, 1, 1, 0, 0) + dns_name("shop.brewbase.test") + struct.pack("!HH", 1, 1)
         + struct.pack("!HHHIH", 0xC00C, 1, 1, 300, 4) + SERVER_IP)
    out = []
    up = lambda t, seg, proto, ident: out.append((t, ethernet(ROUTER_MAC, CLIENT_MAC, ipv4(CLIENT_IP, SERVER_IP if proto == 6 else ROUTER_IP, proto, seg, 64, ident))))
    down = lambda t, seg, proto, ident, ttl: out.append((t, ethernet(CLIENT_MAC, ROUTER_MAC, ipv4(SERVER_IP if proto == 6 else ROUTER_IP, CLIENT_IP, proto, seg, ttl, ident))))
    c, s = CLIENT_IP, SERVER_IP
    up(0.000000, udp(c, ROUTER_IP, CLIENT_DNS_PORT, 53, q), 17, 0x3a01)
    down(0.004210, udp(ROUTER_IP, c, 53, CLIENT_DNS_PORT, r), 17, 0x9b44, 64)
    up(0.005032, tcp(c, s, CLIENT_TCP_PORT, 80, C_ISN, 0, SYN, 64240, options=SYN_OPTS), 6, 0x3a02)
    down(0.028114, tcp(s, c, 80, CLIENT_TCP_PORT, S_ISN, C_ISN + 1, SYN | ACK, 65160, options=SYN_OPTS), 6, 0x0000, 52)
    up(0.028201, tcp(c, s, CLIENT_TCP_PORT, 80, C_ISN + 1, S_ISN + 1, ACK, 502), 6, 0x3a03)
    up(0.028390, tcp(c, s, CLIENT_TCP_PORT, 80, C_ISN + 1, S_ISN + 1, PSH | ACK, 502, HTTP_REQUEST), 6, 0x3a04)
    cseq = C_ISN + 1 + len(HTTP_REQUEST)
    down(0.051377, tcp(s, c, 80, CLIENT_TCP_PORT, S_ISN + 1, cseq, ACK, 509), 6, 0x51d0, 52)
    down(0.052040, tcp(s, c, 80, CLIENT_TCP_PORT, S_ISN + 1, cseq, PSH | ACK, 509, HTTP_RESPONSE), 6, 0x51d1, 52)
    sseq = S_ISN + 1 + len(HTTP_RESPONSE)
    up(0.052110, tcp(c, s, CLIENT_TCP_PORT, 80, cseq, sseq, ACK, 501), 6, 0x3a05)
    up(0.052655, tcp(c, s, CLIENT_TCP_PORT, 80, cseq, sseq, FIN | ACK, 501), 6, 0x3a06)
    down(0.075802, tcp(s, c, 80, CLIENT_TCP_PORT, sseq, cseq + 1, FIN | ACK, 509), 6, 0x51d2, 52)
    up(0.075870, tcp(c, s, CLIENT_TCP_PORT, 80, cseq + 1, sseq + 1, ACK, 501), 6, 0x3a07)
    return out


def write_pcap(path):
    with open(path, "wb") as f:
        f.write(struct.pack("<IHHiIII", 0xA1B2C3D4, 2, 4, 0, 0, 65535, 1))   # classic pcap, Ethernet link type
        for t, frame in frames():
            sec = START + int(t)
            usec = round((t - int(t)) * 1_000_000)
            f.write(struct.pack("<IIII", sec, usec, len(frame), len(frame)) + frame)


if __name__ == "__main__":
    target = os.path.join(os.path.dirname(os.path.abspath(__file__)), "brewbase-menu.pcap")
    write_pcap(target)
    print(f"wrote {target}")
