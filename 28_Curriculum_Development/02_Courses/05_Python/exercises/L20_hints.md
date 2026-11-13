# C05-L20 Cloud SDK basics with boto3, and Azure and Google equivalents: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: which call and what it returns</summary>

`ec2.describe_security_groups()` returns `SecurityGroups`, each with a `GroupId`, a `GroupName` and `IpPermissions` (the ingress rules). Use `ec2.get_paginator("describe_security_groups").paginate()` and loop over the pages. Print one group in a moto test to see the exact dictionary shape before writing the logic.
</details>

<details>
<summary>Hint 2: what one rule looks like</summary>

A rule is a dictionary such as `{"IpProtocol": "tcp", "FromPort": 22, "ToPort": 22, "IpRanges": [{"CidrIp": "0.0.0.0/0"}], "Ipv6Ranges": [], ...}`. A rule for all protocols has `"IpProtocol": "-1"` and may have no `FromPort` or `ToPort` at all, so use `.get()`.
</details>

<details>
<summary>Hint 3: two small questions per rule</summary>

Split the decision into two boolean expressions, one for "does this rule cover port 22?" (protocol `-1`, or TCP with `FromPort <= 22 <= ToPort`) and one for "is it open to the world?" (`CidrIp == "0.0.0.0/0"` in `IpRanges`, or `CidrIpv6 == "::/0"` in `Ipv6Ranges`). Report the group when both are true for the same rule. Test the two expressions separately in your head with the cases from the acceptance criteria.
</details>

<details>
<summary>Hint 4: creating test data with moto</summary>

`ec2.create_security_group(GroupName="x", Description="x")` returns the `GroupId`; `ec2.authorize_security_group_ingress(GroupId=gid, IpPermissions=[{"IpProtocol": "tcp", "FromPort": 22, "ToPort": 22, "IpRanges": [{"CidrIp": "0.0.0.0/0"}]}])` adds a rule; for IPv6 use `"Ipv6Ranges": [{"CidrIpv6": "::/0"}]`. A small helper `make_sg(ec2, name, perms)` keeps each test to three lines. The default security group that moto creates in the default VPC must not appear in your results; assert on the exact list.
</details>

<details>
<summary>Hint 5: keeping the old code working</summary>

Give the new parameter of `build_report` a default (`open_ssh=None`) and treat `None` as an empty list, so the tests you already have still pass. Then add the new key to `has_findings` and to the table. Run `bash check.sh` at the end: the seeded account must still produce the same results for everything else.
</details>
