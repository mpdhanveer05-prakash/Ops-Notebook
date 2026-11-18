#!/usr/bin/env python3
"""A tiny, read-only dissector for classic pcap files of Ethernet/IPv4/TCP/UDP traffic (C04-LAB01).

    python3 read_capture.py brewbase-menu.pcap          # one line per frame, layer by layer
    python3 read_capture.py brewbase-menu.pcap --facts  # key=value facts used by check.sh

It does what Wireshark's packet details pane does, in about 100 lines, so you can see that "dissecting"
is just reading fixed-size headers in order. It also verifies every IPv4, TCP and UDP checksum.
"""
import struct
import sys


def csum(data):
    if len(data) % 2:
        data += b"\0"
    s = sum(struct.unpack(f"!{len(data) // 2}H", data))
    while s >> 16:
        s = (s & 0xFFFF) + (s >> 16)
    return s  # 0xFFFF means the checksum inside the data was correct


def mac(b):
    return ":".join(f"{x:02x}" for x in b)


def ip(b):
    return ".".join(str(x) for x in b)


def frames(path):
    with open(path, "rb") as f:
        data = f.read()
    magic = struct.unpack("<I", data[:4])[0]
    if magic != 0xA1B2C3D4:
        sys.exit("not a little-endian classic pcap file (pcapng is not supported by this small reader)")
    pos, n = 24, 0
    first = None
    while pos < len(data):
        sec, usec, incl, orig = struct.unpack("<IIII", data[pos:pos + 16])
        n += 1
        t = sec + usec / 1e6
        first = t if first is None else first
        yield n, t - first, data[pos + 16:pos + 16 + incl]
        pos += 16 + incl


def dissect(n, rel, fr):
    d = {"no": n, "time": rel, "len": len(fr)}
    d["eth_dst"], d["eth_src"] = mac(fr[0:6]), mac(fr[6:12])
    d["ethertype"] = struct.unpack("!H", fr[12:14])[0]
    pkt = fr[14:]
    ihl = (pkt[0] & 0x0F) * 4
    total, ident, _, ttl, proto = struct.unpack("!HHHBB", pkt[2:10])
    d.update(ip_version=pkt[0] >> 4, ip_hlen=ihl, ip_len=total, ip_id=ident, ttl=ttl, proto=proto,
             ip_src=ip(pkt[12:16]), ip_dst=ip(pkt[16:20]), ip_ok=csum(pkt[:ihl]) == 0xFFFF)
    seg = pkt[ihl:total]
    pseudo = pkt[12:20] + struct.pack("!BBH", 0, proto, len(seg))
    d["l4_ok"] = csum(pseudo + seg) == 0xFFFF
    if proto == 6:
        sp, dp, seq, ack, off, flags, win = struct.unpack("!HHIIBBH", seg[:16])
        hl = (off >> 4) * 4
        names = [nm for bit, nm in ((1, "FIN"), (2, "SYN"), (4, "RST"), (8, "PSH"), (16, "ACK")) if flags & bit]
        d.update(l4="TCP", sport=sp, dport=dp, seq=seq, ack=ack, tcp_hlen=hl, flags=",".join(names), win=win,
                 payload=seg[hl:])
    elif proto == 17:
        sp, dp, ulen = struct.unpack("!HHH", seg[:6])
        d.update(l4="UDP", sport=sp, dport=dp, flags="", payload=seg[8:ulen])
    return d


def describe(d):
    p = d["payload"]
    app = ""
    if d["l4"] == "UDP" and 53 in (d["sport"], d["dport"]):
        app = "DNS " + ("response" if p[2] & 0x80 else "query")
    elif p[:4] in (b"GET ", b"HTTP"):
        app = "HTTP " + p.split(b"\r\n", 1)[0].decode()
    line = (f"{d['no']:>2} {d['time']:9.6f}s {d['len']:>4}B | Eth {d['eth_src']} -> {d['eth_dst']} | "
            f"IPv4 {d['ip_src']} -> {d['ip_dst']} TTL {d['ttl']} | {d['l4']} {d['sport']} -> {d['dport']} "
            f"{('[' + d['flags'] + ']') if d['flags'] else ''} len {len(p)}")
    ok = "" if d["ip_ok"] and d["l4_ok"] else "  ** BAD CHECKSUM **"
    return line + (f" | {app}" if app else "") + ok


def facts(ds):
    http_req = next(d for d in ds if d["payload"].startswith(b"GET "))
    http_resp = next(d for d in ds if d["payload"].startswith(b"HTTP/"))
    syn = next(d for d in ds if d["flags"] == "SYN")
    req_line = http_req["payload"].split(b"\r\n", 1)[0].decode()
    host = [ln for ln in http_req["payload"].split(b"\r\n") if ln.lower().startswith(b"host:")][0][5:].strip().decode()
    out = {
        "frames": len(ds),
        "client_mac": http_req["eth_src"],
        "gateway_mac": http_req["eth_dst"],
        "client_ip": http_req["ip_src"],
        "server_ip": http_req["ip_dst"],
        "dns_server_ip": next(d for d in ds if d["l4"] == "UDP")["ip_dst"],
        "client_port": http_req["sport"],
        "server_port": http_req["dport"],
        "request_line": req_line,
        "host_header": host,
        "http_status": http_resp["payload"].split(b" ")[1].decode(),
        "request_frame": http_req["no"],
        "response_frame": http_resp["no"],
        "syn_frame": syn["no"],
        "client_ttl": http_req["ttl"],
        "server_ttl": http_resp["ttl"],
        "server_hops": 64 - http_resp["ttl"],
        "request_frame_bytes": http_req["len"],
        "request_http_bytes": len(http_req["payload"]),
        "all_checksums_ok": all(d["ip_ok"] and d["l4_ok"] for d in ds),
    }
    return out


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    ds = [dissect(*f) for f in frames(sys.argv[1])]
    if "--facts" in sys.argv:
        for k, v in facts(ds).items():
            print(f"{k}={v}")
    else:
        for d in ds:
            print(describe(d))
