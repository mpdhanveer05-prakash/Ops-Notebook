# C05-L20 Cloud SDK basics with boto3, and Azure and Google equivalents: reference solution

Verified on 2026-11-13 with CPython 3.13.17, boto3 1.44.2, moto 5.2.5, pytest 9.2.0 and pytest-socket 0.8.1, applied to the LAB20 `solution/cloudaudit.py`: all 13 tests passed with `--disable-socket`, and the lab's `check.sh` still passed on the seeded account. Nothing was run against a real account.

## 1. The finder

Add to `cloudaudit.py`:

```python
def find_open_ssh(ec2) -> list[str]:
    """Names of security groups that allow SSH (TCP 22) from anywhere (IPv4 or IPv6). Read-only."""
    found = []
    for page in ec2.get_paginator("describe_security_groups").paginate():
        for sg in page["SecurityGroups"]:
            for perm in sg.get("IpPermissions", []):
                proto, lo, hi = perm.get("IpProtocol"), perm.get("FromPort"), perm.get("ToPort")
                covers_ssh = proto == "-1" or (proto in ("tcp", "6") and lo is not None and lo <= 22 <= hi)
                from_anywhere = any(r.get("CidrIp") == "0.0.0.0/0" for r in perm.get("IpRanges", [])) or any(
                    r.get("CidrIpv6") == "::/0" for r in perm.get("Ipv6Ranges", [])
                )
                if covers_ssh and from_anywhere:
                    found.append(sg["GroupName"])
                    break
    return sorted(found)
```

How it decides: a rule *covers SSH* if its protocol is `-1` (all traffic) or TCP (the API reports `"tcp"`, and may report the protocol number `"6"`) with a port range that includes 22. A rule is *from anywhere* if it has the IPv4 range `0.0.0.0/0` or the IPv6 range `::/0`. A group is reported once, even if several rules match. It only calls `describe_security_groups` through the paginator, so it is read-only and complete for large accounts.

## 2. Wiring it into the report

```python
# build_report gets an optional parameter so the earlier tests keep working:
def build_report(instances, volumes, buckets, region, account, open_ssh=None) -> dict:
    ...
        "open_ssh": sorted(open_ssh or []),

# has_findings:
    return bool(report["stopped_instances"] or report["unattached_volumes"] or report["open_ssh"]
                or any(report["missing_owner"].values()))

# render_table: one more line
    lines.append(f"open SSH to world    : {len(report['open_ssh'])}  {' '.join(report['open_ssh'])}")

# main(): pass the result in
    report = build_report(find_instances(ec2), find_volumes(ec2), find_buckets(s3), session.region_name, account, find_open_ssh(ec2))
```

Extra IAM permission for the audit role: `ec2:DescribeSecurityGroups`. The fix mode is unchanged and still needs `ec2:CreateTags` and `s3:PutBucketTagging`.

## 3. The tests (append to `tests/test_audit.py`)

```python
def make_sg(ec2, name, perms):
    gid = ec2.create_security_group(GroupName=name, Description=name)["GroupId"]
    if perms:
        ec2.authorize_security_group_ingress(GroupId=gid, IpPermissions=perms)


def tcp(lo, hi, **source):
    return {"IpProtocol": "tcp", "FromPort": lo, "ToPort": hi, **source}


WORLD4 = {"IpRanges": [{"CidrIp": "0.0.0.0/0"}]}
WORLD6 = {"Ipv6Ranges": [{"CidrIpv6": "::/0"}]}
OFFICE = {"IpRanges": [{"CidrIp": "203.0.113.0/24"}]}


def test_ssh_open_to_the_world_is_found(aws):
    ec2, _ = aws
    make_sg(ec2, "ssh-world", [tcp(22, 22, **WORLD4)])
    make_sg(ec2, "ssh-world-v6", [tcp(22, 22, **WORLD6)])
    assert ca.find_open_ssh(ec2) == ["ssh-world", "ssh-world-v6"]


def test_restricted_other_port_and_empty_groups_are_not_found(aws):
    ec2, _ = aws
    make_sg(ec2, "ssh-office", [tcp(22, 22, **OFFICE)])
    make_sg(ec2, "https-world", [tcp(443, 443, **WORLD4)])
    make_sg(ec2, "no-rules", [])
    assert ca.find_open_ssh(ec2) == []


def test_port_ranges_and_all_traffic_rules_cover_ssh(aws):
    ec2, _ = aws
    make_sg(ec2, "range-world", [tcp(0, 1024, **WORLD4)])
    make_sg(ec2, "all-traffic", [{"IpProtocol": "-1", **WORLD4}])
    assert ca.find_open_ssh(ec2) == ["all-traffic", "range-world"]


def test_open_ssh_makes_the_report_a_finding(aws):
    ec2, s3 = aws
    make_sg(ec2, "ssh-world", [tcp(22, 22, **WORLD4)])
    report = ca.build_report([], [], [], REGION, "123456789012", ca.find_open_ssh(ec2))
    assert report["open_ssh"] == ["ssh-world"]
    assert ca.has_findings(report)
```

## Marking notes

- **Detection logic (35 %):** IPv4 and IPv6 "anywhere", port 22 inside a range, all-traffic rules, other ports and private CIDRs ignored, one entry per group.
- **Read-only and complete (20 %):** uses the paginator; no write calls; the IAM permission is documented.
- **Report integration (15 %):** `open_ssh` key, table line, exit code 1 through `has_findings`; earlier tests and `check.sh` still pass (the optional parameter).
- **Tests (25 %):** at least four, in process with moto, passing with `--disable-socket`, each asserting a distinct case.
- **Hygiene (5 %):** no keys in code, no real account used.
- Common errors: checking only `FromPort == 22` (misses 0-1024 and all-traffic rules); forgetting `::/0`; treating `0.0.0.0/0` on port 443 as a finding; reading only the first page (no paginator); matching `IpProtocol == "tcp"` only and missing `"-1"`; changing `build_report`'s signature without a default and breaking the existing tests.
