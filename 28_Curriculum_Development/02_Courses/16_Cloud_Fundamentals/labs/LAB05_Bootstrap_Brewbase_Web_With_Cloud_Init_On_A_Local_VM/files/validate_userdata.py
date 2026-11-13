#!/usr/bin/env python3
"""Offline checker for the C16-LAB05 user-data file (no VM needed).

Usage: validate_userdata.py USER_DATA_FILE PUBLIC_KEY_FILE
Prints PASS/FAIL lines and exits 1 if any check fails.
It checks the points a first boot depends on. It is NOT a replacement for
`cloud-init schema --config-file FILE` on a machine that has cloud-init.
"""
import re
import sys

import yaml


def flatten(cmd):
    """A runcmd entry is a string or a list of words; return one string."""
    if isinstance(cmd, list):
        return " ".join(str(x) for x in cmd)
    return str(cmd)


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

    # users
    user = None
    for u in data.get("users") or []:
        if isinstance(u, dict) and u.get("name") == "brewops":
            user = u
    if user and user.get("lock_passwd") is True:
        ok("user brewops exists, is not root, has password login locked")
    elif user:
        bad("user brewops must set lock_passwd: true")
    else:
        bad("no user named brewops in users:")

    pub = open(pub_path, encoding="utf-8").read().split()
    want = pub[0] + " " + pub[1]
    keys = [" ".join(str(k).split()[:2]) for k in (user or {}).get("ssh_authorized_keys") or []]
    if want in keys:
        ok("user brewops authorises the key in id_lab.pub")
    else:
        bad("user brewops does not authorise the key in id_lab.pub (missing or wrong key)")

    if "nginx" in (data.get("packages") or []):
        ok("nginx is in packages")
    else:
        bad("nginx is not in packages")

    files = {f.get("path"): f for f in data.get("write_files") or [] if isinstance(f, dict)}
    page = files.get("/var/www/brewbase/index.html")
    if page and "Brewbase" in str(page.get("content") or ""):
        ok("Brewbase page is written to /var/www/brewbase/index.html")
    else:
        bad("write_files has no /var/www/brewbase/index.html containing the word Brewbase")

    conf = files.get("/etc/nginx/conf.d/brewbase.conf")
    if not conf:
        bad("write_files has no /etc/nginx/conf.d/brewbase.conf")
    else:
        listens = re.findall(r"^\s*listen\s+([^;]+);", str(conf.get("content") or ""), re.M)
        public = [x.strip() for x in listens if not x.strip().startswith(("127.", "[::1]"))]
        if any(re.search(r"(^|:)80(\s|$)", x) for x in public):
            ok("nginx server block listens on port 80, not only on loopback")
        else:
            bad("nginx listen directives " + str(listens) + " do not serve port 80 on a non-loopback address")

    bad_perm = [p for p, f in files.items() if "permissions" in f and not isinstance(f["permissions"], str)]
    if bad_perm:
        bad("permissions must be quoted strings (YAML reads 0644 as a number): " + ", ".join(bad_perm))
    else:
        ok("every permissions value is a quoted string")

    cmds = [flatten(c) for c in data.get("runcmd") or []]
    if any(re.search(r"\brm\b.*sites-enabled/default", c) for c in cmds):
        ok("the default nginx site is removed")
    else:
        bad("runcmd does not remove /etc/nginx/sites-enabled/default (it would answer on port 80 first)")

    allows = [c for c in cmds if re.match(r"ufw\s+allow\b", c)]
    ports = [re.sub(r"\s+", "", c.split("allow", 1)[1]).strip('"\'') for c in allows]
    enabled = any(re.match(r"ufw\s+(--force\s+)?enable\b", c) or re.match(r"ufw\s+enable\s+--force", c) for c in cmds)
    order_ok = enabled and max([i for i, c in enumerate(cmds) if "ufw" in c and "enable" in c] or [-1]) > max(
        [i for i, c in enumerate(cmds) if re.match(r"ufw\s+allow\b", c)] or [-1])
    if "80/tcp" in ports and set(ports) <= {"80/tcp", "22/tcp"} and enabled and order_ok:
        ok("firewall allows 80/tcp (and at most 22/tcp) and is enabled after the allow rules")
    elif not allows:
        bad("runcmd has no ufw allow rule for 80/tcp")
    elif not enabled or not order_ok:
        bad("ufw must be enabled after the allow rules, otherwise you lock yourself out")
    else:
        bad("firewall opens ports other than 80/tcp: " + ", ".join(ports))

    if any(re.search(r"systemctl\s+enable\s+(--now\s+)?nginx", c) for c in cmds):
        ok("nginx is enabled and started")
    else:
        bad("runcmd does not enable and start nginx")

    if "PRIVATE KEY" in text or re.search(r"^\s*(passwd|plain_text_passwd):", text, re.M):
        bad("the file contains a private key or a password: only public keys belong in user-data")
    else:
        ok("no private key or password in the file")
    return 1 if fails else 0


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    sys.exit(main(sys.argv[1], sys.argv[2]))
