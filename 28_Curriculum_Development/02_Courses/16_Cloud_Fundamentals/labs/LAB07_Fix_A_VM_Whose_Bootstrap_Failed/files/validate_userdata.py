#!/usr/bin/env python3
"""Offline checker for the LAB07 user-data file (no VM needed).

Usage: validate_userdata.py USER_DATA_FILE PUBLIC_KEY_FILE
Prints PASS/FAIL lines and exits 1 if any check fails.
It mimics what you would conclude from cloud-init's logs; it is NOT a replacement for
`cloud-init schema --config-file` on a real machine.
"""
import re
import sys

import yaml


def main(ud_path, pub_path):
    fails = 0

    def ok(msg):
        print("PASS " + msg)

    def bad(msg):
        nonlocal fails
        fails += 1
        print("FAIL " + msg)

    text = open(ud_path, encoding="utf-8").read().replace("\r\n", "\n")
    if text.startswith("#cloud-config\n"):
        ok("first line is #cloud-config")
    else:
        bad("first line must be exactly #cloud-config")
    try:
        data = yaml.safe_load(text)
    except yaml.YAMLError as exc:
        mark = getattr(exc, "problem_mark", None)
        where = f" (line {mark.line + 1}, column {mark.column + 1})" if mark else ""
        bad(f"user-data is not valid YAML{where}: cloud-init would ignore the whole file")
        return 1
    if not isinstance(data, dict):
        bad("user-data does not parse to a mapping")
        return 1
    ok("user-data parses as YAML")

    pub = open(pub_path, encoding="utf-8").read().split()
    want = pub[0] + " " + pub[1]
    keys = []
    for u in data.get("users") or []:
        if isinstance(u, dict) and u.get("name") == "brewops":
            keys = [" ".join(str(k).split()[:2]) for k in u.get("ssh_authorized_keys") or []]
    if want in keys:
        ok("user brewops authorises the key in id_lab.pub")
    else:
        bad("user brewops does not authorise the key in id_lab.pub (wrong or missing key)")

    files = {f.get("path"): f for f in data.get("write_files") or [] if isinstance(f, dict)}
    conf = files.get("/etc/nginx/conf.d/brewbase.conf")
    if not conf:
        bad("no write_files entry for /etc/nginx/conf.d/brewbase.conf")
    else:
        body = conf.get("content") or ""
        listens = re.findall(r"^\s*listen\s+([^;]+);", body, re.M)
        public = [x for x in listens if not x.strip().startswith("127.") and not x.strip().startswith("[::1]")]
        if listens and public:
            ok("nginx listens on a non-loopback address (" + public[0].strip() + ")")
        else:
            bad("nginx listen directive(s) " + str(listens) + " bind only to loopback: nothing outside the VM can connect")
    page = files.get("/var/www/brewbase/index.html")
    if page and "Brewbase" in (page.get("content") or ""):
        ok("Brewbase page is written to /var/www/brewbase/index.html")
    else:
        bad("Brewbase page missing from write_files")
    if "nginx" in (data.get("packages") or []):
        ok("nginx is in packages")
    else:
        bad("nginx is not in packages")
    return 1 if fails else 0


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    sys.exit(main(sys.argv[1], sys.argv[2]))
