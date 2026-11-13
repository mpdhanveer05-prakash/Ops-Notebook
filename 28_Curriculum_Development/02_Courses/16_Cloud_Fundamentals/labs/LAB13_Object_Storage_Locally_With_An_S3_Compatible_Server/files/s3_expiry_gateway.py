#!/usr/bin/env python3
"""A 60-line gateway that adds ONE behaviour moto does not have: enforcing the expiry of SigV4 presigned URLs.

Why it exists: the moto mock accepts a presigned URL forever. Real S3-compatible services return
403 AccessDenied ("Request has expired") once X-Amz-Date + X-Amz-Expires has passed. This gateway sits in
front of moto, checks that one rule, and forwards everything else unchanged. It does NOT verify signatures.

Usage: python s3_expiry_gateway.py [--listen 5056] [--upstream 5055]
"""
import argparse
import calendar
import http.client
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit

HOP = {"connection", "keep-alive", "transfer-encoding", "te", "trailer", "upgrade", "proxy-authorization",
       "proxy-authenticate", "expect", "host"}
EXPIRED = (b'<?xml version="1.0" encoding="UTF-8"?><Error><Code>AccessDenied</Code>'
           b"<Message>Request has expired</Message></Error>")


def expiry_epoch(query):
    """Return the expiry time (epoch seconds) of a SigV4 presigned URL, or None if the request is not presigned."""
    q = parse_qs(query)
    if "X-Amz-Expires" not in q or "X-Amz-Date" not in q:
        return None
    signed = calendar.timegm(time.strptime(q["X-Amz-Date"][0], "%Y%m%dT%H%M%SZ"))
    return signed + int(q["X-Amz-Expires"][0])


class Gateway(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    upstream = 5055

    def _send(self, status, headers, body):
        self.send_response(status)
        for k, v in headers:
            if k.lower() not in HOP and k.lower() != "content-length":
                self.send_header(k, v)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def _handle(self):
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length) if length else b""
        exp = expiry_epoch(urlsplit(self.path).query)
        if exp is not None and time.time() > exp:
            return self._send(403, [("Content-Type", "application/xml")], EXPIRED)
        conn = http.client.HTTPConnection("127.0.0.1", self.upstream, timeout=30)
        headers = {k: v for k, v in self.headers.items() if k.lower() not in HOP}
        headers["Host"] = self.headers.get("Host", f"127.0.0.1:{self.upstream}")
        conn.request(self.command, self.path, body=body or None, headers=headers)
        resp = conn.getresponse()
        data = resp.read()
        self._send(resp.status, resp.getheaders(), data)
        conn.close()

    do_GET = do_PUT = do_POST = do_DELETE = do_HEAD = _handle

    def log_message(self, fmt, *args):
        pass


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--listen", type=int, default=5056)
    ap.add_argument("--upstream", type=int, default=5055)
    a = ap.parse_args()
    Gateway.upstream = a.upstream
    ThreadingHTTPServer(("127.0.0.1", a.listen), Gateway).serve_forever()


if __name__ == "__main__":
    main()
