#!/usr/bin/env python3
"""Brewbase policy evaluator: a small, provider-neutral teaching model of cloud access evaluation.

It is NOT AWS IAM, Azure RBAC or Google IAM. It copies the shared core idea:
  1. Any matching Deny (identity policy, resource policy or guardrail) wins.
  2. If the guardrails contain Allow statements, one must match (a ceiling).
  3. Otherwise an Allow from an identity policy OR a resource policy is enough (same account).
  4. Nothing matched: implicit deny (default deny).

Usage:
  python policy_eval.py --policies a.json [--policies b.json] --request '{"principal": ...}'
  python policy_eval.py --policies a.json --requests requests.json
  python policy_eval.py --policies a.json --tests tests.json      (exit 1 if any test fails)
"""
import argparse
import fnmatch
import ipaddress
import json
import sys


def load_policy_set(*paths):
    merged = {"guardrails": [], "identity_policies": {}, "resource_policies": {}}
    for p in paths:
        with open(p, encoding="utf-8") as fh:
            doc = json.load(fh)
        merged["guardrails"] += doc.get("guardrails", [])
        for k, v in doc.get("identity_policies", {}).items():
            merged["identity_policies"].setdefault(k, []).extend(v)
        for k, v in doc.get("resource_policies", {}).items():
            merged["resource_policies"].setdefault(k, []).extend(v)
    return merged


def _match(patterns, value):
    return any(fnmatch.fnmatchcase(value, p) for p in patterns)


def _holds(key, expected, ctx):
    """Does one condition key hold for this request context?"""
    if key == "source_ip_in":
        ip = ctx.get("source_ip")
        if not ip:
            return False
        return any(ipaddress.ip_address(ip) in ipaddress.ip_network(c) for c in expected)
    if key == "hour_utc_between":
        hour = ctx.get("hour_utc")
        return hour is not None and expected[0] <= hour < expected[1]
    if key.startswith("principal_tag."):
        actual = ctx.get("principal_tags", {}).get(key.split(".", 1)[1])
    elif key.startswith("resource_tag."):
        actual = ctx.get("resource_tags", {}).get(key.split(".", 1)[1])
    else:
        actual = ctx.get(key)
    if isinstance(expected, list):
        return actual in expected
    return actual == expected


def _cond_ok(stmt, ctx):
    cond = stmt.get("condition", {})
    unless = stmt.get("unless", {})
    failed = [k for k, v in cond.items() if not _holds(k, v, ctx)]
    unless_true = bool(unless) and all(_holds(k, v, ctx) for k, v in unless.items())
    return (not failed and not unless_true), failed, unless_true


def _statements(ps, req):
    """Yield (layer, policy_name, statement) for every statement that could apply to this principal/resource."""
    for i, s in enumerate(ps["guardrails"]):
        yield "guardrail", s.get("sid", f"guardrail#{i}"), s
    for name, stmts in ps["identity_policies"].items():
        if fnmatch.fnmatchcase(req["principal"], name):
            for s in stmts:
                yield "identity", name, s
    for name, stmts in ps["resource_policies"].items():
        for s in stmts:
            if _match(s.get("principals", []), req["principal"]):
                yield "resource", name, s


def evaluate(ps, req):
    ctx = req.get("context", {})
    allows, ceilings, denies, near = [], [], [], []
    has_ceiling = any(s.get("effect") == "Allow" for s in ps["guardrails"])
    for layer, name, s in _statements(ps, req):
        if not (_match(s.get("actions", []), req["action"]) and _match(s.get("resources", []), req["resource"])):
            continue
        ok, failed, unless_true = _cond_ok(s, ctx)
        who = {"layer": layer, "policy": name, "sid": s.get("sid", "?")}
        if not ok:
            if s["effect"] == "Allow":
                near.append({**who, "failed_condition": failed or ["unless"]})
            continue
        if s["effect"] == "Deny":
            denies.append(who)
        elif layer == "guardrail":
            ceilings.append(who)
        else:
            allows.append(who)
    if denies:
        d = denies[0]
        return {"decision": "Deny", "reason": f"explicit deny in {d['layer']}", "deciding": d, "near_misses": near}
    if has_ceiling and not ceilings:
        return {"decision": "Deny", "reason": "guardrail ceiling: no guardrail allows this", "deciding": None, "near_misses": near}
    if allows:
        a = allows[0]
        return {"decision": "Allow", "reason": f"allowed by {a['layer']} policy", "deciding": a, "near_misses": near}
    why = "implicit deny: no statement allows this"
    if near:
        why += " (an allow exists but its condition failed)"
    return {"decision": "Deny", "reason": why, "deciding": None, "near_misses": near}


def fmt(req, res):
    d = res["deciding"]
    by = f"{d['layer']}:{d['policy']}:{d['sid']}" if d else "-"
    line = f"{res['decision'].upper():5} {req['principal']} {req['action']} {req['resource']}  [{res['reason']}; {by}]"
    for n in res["near_misses"]:
        line += f"\n        near miss: {n['layer']}:{n['policy']}:{n['sid']} failed {n['failed_condition']}"
    return line


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--policies", action="append", required=True)
    ap.add_argument("--request")
    ap.add_argument("--requests")
    ap.add_argument("--tests")
    ap.add_argument("--json", action="store_true", help="print machine-readable results")
    a = ap.parse_args(argv)
    ps = load_policy_set(*a.policies)
    if a.request:
        req = json.loads(a.request)
        res = evaluate(ps, req)
        print(json.dumps(res) if a.json else fmt(req, res))
        return 0 if res["decision"] == "Allow" else 1
    if a.requests:
        reqs = json.load(open(a.requests, encoding="utf-8"))
        for r in reqs:
            res = evaluate(ps, r)
            print(f"{r.get('id', ''):>3} " + (json.dumps({'id': r.get('id'), **res}) if a.json else fmt(r, res)))
        return 0
    if a.tests:
        tests = json.load(open(a.tests, encoding="utf-8"))
        bad = 0
        for t in tests:
            res = evaluate(ps, t["request"])
            ok = res["decision"] == t["expect"]
            print(("PASS " if ok else "FAIL ") + f"{t['name']}: expected {t['expect']}, got {res['decision']} ({res['reason']})")
            bad += not ok
        print(f"{len(tests) - bad}/{len(tests)} tests passed")
        return 1 if bad else 0
    ap.error("give --request, --requests or --tests")


if __name__ == "__main__":
    sys.exit(main())
