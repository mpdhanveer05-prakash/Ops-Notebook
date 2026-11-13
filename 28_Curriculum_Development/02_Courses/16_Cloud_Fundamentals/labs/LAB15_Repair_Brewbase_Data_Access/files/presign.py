#!/usr/bin/env python3
"""presign.py: make a presigned GET URL for the lab object store stand-in (stretch goal of C16-LAB15).
  python3 presign.py /receipts-bucket/receipts/order-1.txt --ttl 60                 a URL valid for 60 seconds
  python3 presign.py /receipts-bucket/receipts/order-1.txt --ttl 60 --offset-s -4000   the signer's clock is 4000 s slow: the URL is already expired
The store compares the expiry with ITS clock, so a signer with a wrong clock makes URLs that fail at once (or are not yet valid)."""
import argparse, os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from minis3 import sign

ap = argparse.ArgumentParser()
ap.add_argument("path")
ap.add_argument("--ttl", type=int, default=60)
ap.add_argument("--offset-s", type=int, default=0, help="pretend the signer's clock is off by this many seconds")
ap.add_argument("--base", default="http://127.0.0.1:9100")
a = ap.parse_args()
exp = int(time.time() + a.offset_s + a.ttl)
print("%s%s?exp=%d&sig=%s" % (a.base, a.path, exp, sign(a.path, str(exp))))
