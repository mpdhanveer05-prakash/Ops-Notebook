#!/usr/bin/env python3
"""Review checklist for the C16-LAB10 Brewbase network diagram (Mermaid flowchart).

Usage: review_diagram.py DIAGRAM.mmd [EXPLANATION.md]

The checker reads node labels, subgraph labels and arrows. It enforces a few drawing conventions so that the
checklist can be run by a machine; it does not understand networking, so passing it is necessary, not sufficient.

Conventions your diagram must follow:
  - one node or subgraph label per component, with the CIDR written in the label (for example "Public subnet a 10.30.0.0/24")
  - the VPC subgraph label contains the word VPC; zones are named "Zone a", "Zone b" (or AZ a / AZ b)
  - an arrow means "this side opens connections to that side"
Checks: no public database, no overlapping CIDRs (a subnet may sit inside its VPC), egress path via NAT to an internet
gateway, DNS (public and private) defined, object store reached only through a private endpoint, public load balancer
fed from the internet, two zones, and (with an explanation file) at least five "## Path" sections of 25+ words.
"""
import ipaddress
import re
import sys

NODE_RE = re.compile(r'(?<![\w"])([A-Za-z][A-Za-z0-9_]*)\s*(\(\[|\[\(|\[\[|\(\(|\[|\(|\{)\s*"?([^"\]\)\}]*)"?\s*(\]\)|\)\]|\]\]|\)\)|\]|\)|\})')
SUB_RE = re.compile(r'^\s*subgraph\s+([A-Za-z][A-Za-z0-9_]*)\s*(?:\[\s*"?([^"\]]*)"?\s*\])?', re.M)
EDGE_RE = re.compile(r'([A-Za-z][A-Za-z0-9_]*)\s*(?:<)?(?:-{2,3}>?|-\.+->?|={2,}>?)\s*(?:\|[^|]*\|)?\s*([A-Za-z][A-Za-z0-9_]*)')
CIDR_RE = re.compile(r'\b\d{1,3}(?:\.\d{1,3}){3}/\d{1,2}\b')


def parse(text):
    labels = {}
    parents = {}
    stack = []
    edges = []
    for line in text.splitlines():
        s = line.strip()
        if s.startswith("%%") or not s:
            continue
        m = SUB_RE.match(line)
        if m:
            sid, lab = m.group(1), m.group(2) or m.group(1)
            labels[sid] = lab
            parents[sid] = list(stack)
            stack.append(sid)
            continue
        if s == "end":
            if stack:
                stack.pop()
            continue
        for nm in NODE_RE.finditer(line):
            nid, lab = nm.group(1), nm.group(3)
            if labels.get(nid, nid) == nid:
                labels[nid] = lab
            if nid not in parents:
                parents[nid] = list(stack)
        for em in EDGE_RE.finditer(line):
            edges.append((em.group(1), em.group(2)))
        # a bare id on an edge line that has no label yet gets a placeholder
        for a, b in edges:
            labels.setdefault(a, a)
            labels.setdefault(b, b)
            parents.setdefault(a, list(stack))
            parents.setdefault(b, list(stack))
    return labels, parents, edges


def main(path, expl=None):
    fails = []

    def ok(m):
        print("PASS " + m)

    def bad(m):
        fails.append(m)
        print("FAIL " + m)

    text = open(path, encoding="utf-8").read().replace("\r\n", "\n")
    if not re.match(r"\s*(%%.*\n\s*)*(flowchart|graph)\b", text):
        bad("diagram must be a Mermaid flowchart (first non-comment line starts with flowchart)")
        return 1
    labels, parents, edges = parse(text)
    lab = lambda i: labels.get(i, i).lower()
    ids = list(labels)

    def find(rx):
        return [i for i in ids if re.search(rx, lab(i))]

    # 1 no public database
    dbs = find(r"postgres|database|\bdb\b")
    nets = find(r"internet|customers|users")
    if not dbs:
        bad("no database node found (label it PostgreSQL or database)")
    else:
        leaks = []
        for d in dbs:
            if any(re.search(r"public", lab(p)) for p in parents.get(d, [])):
                leaks.append(f"{d} sits inside a public subgraph")
            for a, b in edges:
                if (a in nets and b == d) or (b in nets and a == d):
                    leaks.append(f"{d} is connected directly to the internet side ({a} -> {b})")
        if leaks:
            bad("public database: " + "; ".join(leaks))
        else:
            ok("database is not public and has no direct internet connection")

    # 2 CIDRs
    found = []
    for i in ids:
        for c in CIDR_RE.findall(labels[i]):
            try:
                found.append((i, ipaddress.ip_network(c, strict=True)))
            except ValueError as exc:
                bad(f"invalid CIDR {c} in {i}: {exc}")
    onprem = [ipaddress.ip_network("192.168.0.0/16"), ipaddress.ip_network("10.0.0.0/16")]
    problems = []
    for i, (ia, na) in enumerate(found):
        if any(na.overlaps(o) for o in onprem):
            problems.append(f"{na} ({ia}) overlaps the on-premises ranges 192.168.0.0/16 / 10.0.0.0/16")
        for ib, nb in found[i + 1:]:
            if na.overlaps(nb):
                outer, inner = (ia, ib) if na.prefixlen < nb.prefixlen else (ib, ia)
                if na == nb or "vpc" not in lab(outer):
                    problems.append(f"{na} ({ia}) overlaps {nb} ({ib})")
    if len(found) < 5:
        problems.append(f"only {len(found)} CIDR(s) in labels; expected a VPC and at least four subnets")
    if problems:
        for p in problems:
            bad("cidr: " + p)
    else:
        ok(f"{len(found)} CIDRs, no overlaps, none inside the on-premises ranges")

    # 3 egress
    nat = find(r"\bnat\b")
    igw = find(r"internet gateway|\bigw\b")
    if nat and igw and any(a in nat for a, b in edges) and any(a in nat and b in igw for a, b in edges):
        ok("egress path defined: private subnets -> NAT -> internet gateway")
    else:
        bad("egress path not defined: need a NAT node with an arrow to an internet gateway node, and an arrow into the NAT")

    # 4 DNS
    dns = find(r"dns")
    dnstext = " ".join(lab(i) for i in dns)
    if dns and "public" in dnstext and "private" in dnstext:
        ok("DNS defined: public and private zones")
    else:
        bad("DNS not defined: need public and private DNS zone nodes")

    # 5 object store behind private endpoint
    endp = find(r"endpoint|private link")
    store = [i for i in find(r"object|bucket|blob") if i not in endp]
    if not store or not endp:
        bad("need an object store node and a private endpoint node")
    else:
        direct = [(a, b) for a, b in edges if b in store and a not in endp]
        if direct:
            bad("object store is reached other than through a private endpoint: " + ", ".join(f"{a}->{b}" for a, b in direct))
        elif any(b in store and a in endp for a, b in edges) and any(b in endp for a, b in edges):
            ok("object store is reached only through a private endpoint")
        else:
            bad("private endpoint is not connected between the app tier and the object store")

    # 6 public load balancer
    lb = find(r"load balancer|\balb\b|\blb\b")
    if lb and any(a in nets and b in lb for a, b in edges):
        ok("public load balancer is fed from the internet")
    else:
        bad("no load balancer receiving an arrow from the internet/customers node")

    # 7 two zones
    zones = {m.group(2) for i in ids for m in [re.search(r"(zone|az)[ -]?([a-c])\b", lab(i))] if m}
    if len(zones) >= 2:
        ok(f"{len(zones)} zones drawn")
    else:
        bad("draw at least two zones (Zone a, Zone b)")

    # explanation
    if expl:
        t = open(expl, encoding="utf-8").read().replace("\r\n", "\n")
        parts = re.split(r"^## ", t, flags=re.M)[1:]
        paths = [p for p in parts if p.lower().startswith("path")]
        good = [p for p in paths if len(re.findall(r"\w+", p)) >= 25]
        if len(good) >= 5:
            ok(f"explanation has {len(good)} path sections of 25+ words")
        else:
            bad(f"explanation needs at least five '## Path ...' sections of 25+ words (found {len(good)})")
    return 1 if fails else 0


if __name__ == "__main__":
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    sys.exit(main(*sys.argv[1:]))
