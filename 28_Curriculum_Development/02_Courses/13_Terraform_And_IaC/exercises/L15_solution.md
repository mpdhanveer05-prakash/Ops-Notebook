# C13-L15 Static scanning and an introduction to policy as code: reference solution and marking notes

The reference code is in `labs/LAB15_Break_The_Gate_The_Pull_Request_Blocked_By_Policy/`; `solution.sh` applies the fixes. This solution covers the broader practical assignment.

## Fix summary

| Finding | Tool | Fix |
|---|---|---|
| Public S3 bucket access | Checkov CKV_AWS_19 | Add `aws_s3_bucket_public_access_block` resource |
| SSH open to 0.0.0.0/0 (port 22) | Trivy AVD-AWS-0107 | Restrict CIDR to bastion IP or use SSM |
| Unencrypted EBS volume | Checkov CKV_AWS_8 | Add `encrypted = true` to `aws_ebs_volume` |
| Missing cost-centre tag | Conftest (custom rule) | Add `tags = { cost-centre = "brewbase" }` to resources |
| Blanket skip hiding real issue | Checkov | Remove blanket skip; add targeted skip with reason |

## Acceptable suppression (example)

```hcl
# checkov:skip=CKV_AWS_18:S3 access logging is redundant here; org-wide CloudTrail captures all API events
resource "aws_s3_bucket" "artifacts" {
  bucket = "brewbase-artifacts-${var.env}"
}
```

## Rego policy (policy/tags.rego)

```rego
package main

required_tags := {"cost-centre", "environment", "owner"}

deny[msg] {
  r := input.resource_changes[_]
  startswith(r.type, "aws_")
  r.change.actions[_] != "delete"
  tag := required_tags[_]
  not r.change.after.tags[tag]
  msg := sprintf("%s is missing required tag: %s", [r.address, tag])
}
```

## Policy test (policy/tags_test.rego)

```rego
package main

test_deny_missing_tag {
  deny["aws_instance.web is missing required tag: cost-centre"] with input as {
    "resource_changes": [{
      "address": "aws_instance.web",
      "type": "aws_instance",
      "change": {"actions": ["create"], "after": {"tags": {"environment": "dev"}}}
    }]
  }
}

test_allow_all_tags {
  count(deny) == 0 with input as {
    "resource_changes": [{
      "address": "aws_instance.web",
      "type": "aws_instance",
      "change": {"actions": ["create"], "after": {
        "tags": {"cost-centre": "eng", "environment": "dev", "owner": "platform"}
      }}
    }]
  }
}
```

## Marking notes

| Criterion | Evidence |
|---|---|
| All three tools pass on final plan JSON | `trivy`, `checkov`, `conftest` all exit 0 |
| Blanket skip removed | No `--skip-check` for a broad rule ID |
| One targeted suppression with reason | Inline `checkov:skip` with a comment explaining why |
| Rego policy with tests | `policy/tags.rego` + `policy/tags_test.rego`; `opa test policy/` passes |
| Infracost diff shows cost impact | `infracost diff --path=plan.json` output recorded |

Common errors: fixing a finding by suppressing it without a justification; leaving `--soft-fail` in the CI command (gates never block); writing a Rego rule that matches `delete` actions (resources being destroyed are fine without tags).
