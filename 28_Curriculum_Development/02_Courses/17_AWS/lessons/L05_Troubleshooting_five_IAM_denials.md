---
id: C17-L05
title: "Troubleshooting: five IAM denials"
course: C17
module: C17-M1
lesson_number: 5
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 105
---

## 1. Lesson introduction

IAM denials are the most common obstacle AWS engineers face. The error message `AccessDenied` tells you that your request was refused, but not always why. Finding the denying policy from first principles — without a colleague who built the system — is a core production skill. This lesson is a methodology lesson: you will learn a repeatable diagnostic process, then apply it to five distinct denial categories that cover the IAM failure patterns you will encounter most often in Brewbase production.

The five denials in this lesson are: (1) a permissions boundary that caps an otherwise valid identity policy, (2) a missing `iam:PassRole` for a resource launch, (3) a bucket policy with an explicit deny for non-TLS access, (4) a KMS key policy that omits the calling role, and (5) a condition key mismatch (region or MFA). Each has a distinct diagnostic path and a targeted fix.

## 2. Prerequisites

- Completed C17-L02 and C17-L03 (IAM policy grammar, roles, evaluation logic)
- Understanding of S3 bucket policies and KMS key policies at concept level

## 3. Learning objectives

- Locate the denying policy for an AccessDenied error using the error context, CloudTrail event history and decoded authorization messages
- Distinguish missing allow, explicit deny, permissions-boundary limits, resource-policy denies and failed conditions
- Fix each denial with the narrowest change and prove it with the policy simulator

## 4. Conceptual explanation

### Diagnostic methodology

When you see `AccessDenied`, follow this sequence:

1. **Read the full error message**: Does it name the denying policy type? Modern AWS errors sometimes include `with an explicit deny in a service control policy` or `because no identity-based policy allows the action`. Not all do.

2. **Decode the authorization message** (if available):
```bash
aws sts decode-authorization-message --encoded-message <encoded-string>
```
This decodes the base64 message in some `AccessDenied` errors to show the full evaluation context.

3. **Check CloudTrail event history** (90-day free history, 5-15 minute delay):
```bash
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=s3:PutObject \
  --start-time "2026-11-01T00:00:00Z"
```
Filter by `errorCode: AccessDenied` to find the failed event and its full request context.

4. **Simulate with the policy simulator**:
```bash
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::123456789012:role/brewbase-developer \
  --action-names "s3:PutObject" \
  --resource-arns "arn:aws:s3:::brewbase-menu/test.jpg"
```

5. **Fix with the narrowest change**: Change only what is needed to allow the specific action. Never respond to an AccessDenied by adding `"Action": "*"` or `"Resource": "*"`.

### The five denial categories

| # | Denial type | Diagnostic signal | Root cause |
|---|---|---|---|
| 1 | Permissions boundary caps action | `EvalDecision: explicitDeny`, `SourcePolicyType: IAM Policy` on boundary | Boundary policy does not include this action |
| 2 | Missing `iam:PassRole` | Error: "not authorized to perform: iam:PassRole" | Calling identity lacks `iam:PassRole` on the target role ARN |
| 3 | Bucket policy explicit deny | `EvalDecision: explicitDeny`, `SourcePolicyType: Resource Policy` | Bucket policy denies when `aws:SecureTransport` is false |
| 4 | KMS key policy omits role | `AccessDenied` on `kms:Decrypt` or `kms:GenerateDataKey` | Key policy does not list the calling role as a key user |
| 5 | Condition mismatch | `EvalDecision: implicitDeny` or `explicitDeny` | `aws:RequestedRegion` or `aws:MultiFactorAuthPresent` condition not met |

### Key terms

| Term | Definition |
|---|---|
| `sts decode-authorization-message` | CLI command that decodes the base64 error context in IAM authorization failures |
| CloudTrail event history | 90-day free log of management API calls, searchable in the console and via `lookup-events` |
| `errorCode` | The error code in a CloudTrail event; `AccessDenied` or `Client.UnauthorizedOperation` for IAM denials |
| `iam:PassRole` | An IAM action required when an identity passes a role to an AWS service (e.g. launching EC2 with an instance profile) |
| `aws:SecureTransport` | A condition key that is true when the request used HTTPS; often used in bucket policies to enforce encryption in transit |
| Key policy | A resource-based policy on a KMS key that controls which principals can use it; IAM policies alone are insufficient without key policy access |
| Permissions boundary | A managed policy ceiling on a user or role; even if the identity policy allows an action, the boundary must also allow it |

## 5. Architecture and working principles

```mermaid
%% C17-D02 — IAM policy evaluation order (reference — see L02)
flowchart LR
    A["1. Read error\nmessage"] --> B["2. Decode auth\nmessage (if encoded)"]
    B --> C["3. Check CloudTrail\nevent history"]
    C --> D["4. Simulate with\npolicy simulator"]
    D --> E["5. Fix narrowly\nand verify"]

    subgraph "Five Denial Types"
        F["Boundary caps action"]
        G["Missing PassRole"]
        H["Bucket explicit deny"]
        I["KMS key policy gap"]
        J["Condition mismatch"]
    end
```

## 6. Real-world engineering examples

**PassRole in a deployment pipeline**: A CI/CD pipeline fails with "not authorized to perform iam:PassRole on resource arn:aws:iam::123456789012:role/brewbase-instance-role". The pipeline role has `ec2:RunInstances` but was not given `iam:PassRole`. Adding `iam:PassRole` with `Resource: arn:aws:iam::123456789012:role/brewbase-instance-role` resolves it.

**KMS key policy locks out a new service role**: A database backup lambda function gets `AccessDenied` on `kms:Decrypt`. The KMS key policy lists specific role ARNs from before the lambda was created. Adding the lambda execution role to the key policy's `Key users` section resolves it. IAM policies alone are insufficient for KMS — the key policy must also grant access.

**Condition mismatch after MFA session expires**: A developer's admin role requires `aws:MultiFactorAuthPresent`. They authenticated with MFA 90 minutes ago but the MFA age condition is set to 3600 seconds. The condition now fails. They must re-authenticate with MFA to get a fresh session.

## 7. Technical demonstration

```bash
# Denial 1: Permissions boundary blocks s3:PutObject
# Symptoms: policy simulator shows explicitDeny on the boundary
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::123456789012:role/brewbase-dev-with-boundary \
  --action-names "s3:PutObject" \
  --resource-arns "arn:aws:s3:::brewbase-menu/test.jpg"
# Fix: add s3:PutObject to the permissions boundary policy

# Denial 2: Missing iam:PassRole
# Error: not authorized to perform: iam:PassRole on resource
# Fix: add this statement to the calling identity's policy:
cat << 'EOF'
{
  "Sid": "AllowPassBrewbaseInstanceRole",
  "Effect": "Allow",
  "Action": "iam:PassRole",
  "Resource": "arn:aws:iam::123456789012:role/brewbase-instance-role",
  "Condition": {
    "StringEquals": {"iam:PassedToService": "ec2.amazonaws.com"}
  }
}
EOF

# Denial 3: Bucket policy denies non-TLS access
# Check the bucket policy for a Deny with aws:SecureTransport: false
aws s3api get-bucket-policy --bucket brewbase-menu
# The request must use HTTPS (default AWS CLI behavior without --no-verify-ssl)

# Denial 4: KMS key policy does not include the role
aws kms get-key-policy --key-id alias/brewbase-rds-key --policy-name default
# Check if the role ARN appears in the Statement array; add it to Key users if not

# Denial 5: Region condition mismatch
# Simulate with context entries
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::123456789012:role/brewbase-developer \
  --action-names "ec2:DescribeInstances" \
  --resource-arns "*" \
  --context-entries '[{"ContextKeyName":"aws:RequestedRegion","ContextKeyValues":["eu-west-1"],"ContextKeyType":"string"}]'
# If the SCP or condition restricts to ap-south-1, this returns implicitDeny or explicitDeny
```

## 8. Hands-on lab

See [LAB05 — Five denied Brewbase operations](../labs/LAB05_Five_denied_Brewbase_operations/README.md) for the full instructions.

Lab summary:
- A setup script creates roles, an S3 bucket, and a KMS key with five pre-planted faults
- Starting from five failing CLI commands, diagnose the cause of each denial
- Fix each denial with the narrowest possible change (no wildcards)
- Success: a validation script's five operations succeed and five must-deny checks still fail; incident note written; cleanup script leaves no lab-tagged resources

## 9. Common mistakes and troubleshooting
- **Adding `Action: "*"` to fix an AccessDenied**: This fixes the immediate problem while creating a larger security hole. Always identify the specific action needed and add only that.
- **Forgetting that KMS requires BOTH a key policy and an IAM policy**: IAM policies alone are not sufficient for KMS key operations. The key policy must include the calling principal. Even `AdministratorAccess` does not override a KMS key policy that omits the role.
- **Not checking permissions boundaries**: The policy simulator's output includes `MatchedStatements` — check the `SourcePolicyType` field. If it says `IAM Policy` and the Statement is a Deny, it may be a boundary rather than the identity policy.
- **Assuming root bypasses all**: Even the account root user cannot decrypt data with a KMS key whose key policy does not include root access. KMS key policies are the exception to the rule that root can do anything.
- **Not re-running CloudTrail after the fix**: CloudTrail confirms the fix worked by showing the subsequent successful API call. Without this confirmation, you have only simulated the fix, not verified it in production.
- **Using decode-authorization-message without the right IAM permission**: `sts:DecodeAuthorizationMessage` requires an IAM allow. Add this to your personal role's policy during incident response.

## 10. Best practices

- **Keep CloudTrail enabled at all times**: The 90-day event history is free for management events and is your first tool for diagnosing any IAM problem retrospectively.
- **Build an incident response policy**: Create a read-heavy IAM policy (`iam:Get*`, `iam:List*`, `sts:DecodeAuthorizationMessage`, `cloudtrail:LookupEvents`) and keep it available for incident response use without granting permanent admin access.
- **Write incident notes for every IAM fix**: "AccessDenied on s3:PutObject — missing boundary allowance — added s3:PutObject to boundary at 14:23 UTC" gives future responders the context to understand why the boundary was modified.
- **Fix the most specific layer first**: If a request is denied by a boundary AND an identity policy, fix the identity policy first to understand the boundary's intent, then adjust the boundary if needed.
- **Test fixes before applying to production**: Use the policy simulator with the corrected policy before attaching it to production identities. A wrong fix that changes an Allow to a Deny can be as bad as the original problem.
- **Document KMS key users in a runbook**: Key policy changes are high-risk. Maintain a document listing which roles are key users for each CMK and the business justification.

## 11. Knowledge check

1. **You receive `AccessDenied` on `s3:PutObject`. The IAM policy allows `s3:*` on `arn:aws:s3:::brewbase-menu/*`. Where do you look next?**

<details><summary>Answer</summary>
Check: (1) the S3 bucket policy for an explicit deny statement (e.g. `aws:SecureTransport: false` deny); (2) any permissions boundary on the calling role with `MatchedStatements` in the simulator; (3) SCPs if in an Organization. Run `aws iam simulate-principal-policy` and check `EvalDecision` and `MatchedStatements[*].SourcePolicyType`.
</details>

2. **The error message is "not authorized to perform: iam:PassRole on resource: arn:aws:iam::123456789012:role/brewbase-instance-role". You are trying to launch an EC2 instance. What is the exact fix?**

<details><summary>Answer</summary>
Add an IAM statement to the calling identity's policy: `{"Effect":"Allow","Action":"iam:PassRole","Resource":"arn:aws:iam::123456789012:role/brewbase-instance-role","Condition":{"StringEquals":{"iam:PassedToService":"ec2.amazonaws.com"}}}`. Scope to the specific role ARN and add the `iam:PassedToService` condition to prevent passing the role to any other service.
</details>

3. **A bucket policy denies `s3:PutObject` when `aws:SecureTransport: false`. The developer's CLI command uses HTTPS by default. What could still cause the deny?**

<details><summary>Answer</summary>
The developer may have explicitly passed `--no-verify-ssl` or set the `AWS_CA_BUNDLE` environment variable incorrectly. Also, `aws:SecureTransport` checks the transport protocol, not certificate validity — if the request uses HTTP rather than HTTPS for any reason (unusual for the CLI), it is false. The most common cause is a misconfigured proxy that downgrades HTTPS to HTTP.
</details>

4. **A Lambda function with `AdministratorAccess` policy tries to decrypt data with a KMS CMK. The KMS call returns `AccessDenied`. Why?**

<details><summary>Answer</summary>
KMS CMKs require both an IAM policy AND a key policy that includes the calling principal. `AdministratorAccess` grants IAM permissions for all services, but KMS is an exception: even admin access cannot use a CMK whose key policy does not list the calling role or account. The fix is to add the Lambda execution role ARN to the key policy's `Key users` section.
</details>

5. **What is `sts:DecodeAuthorizationMessage` and when do you use it?**

<details><summary>Answer</summary>
`sts:DecodeAuthorizationMessage` decodes the base64-encoded error message embedded in some `AccessDenied` responses. The decoded message contains the full policy evaluation context — which policies were evaluated, which statement denied the request, and the request details. Use it immediately when you receive a `Client.UnauthorizedOperation` or `AccessDenied` error that includes an `encoded message` field. The calling identity needs `sts:DecodeAuthorizationMessage` permission to run the command.
</details>

6. **A developer's MFA-protected role session fails 90 minutes after sign-in. The trust policy condition is `"aws:MultiFactorAuthAge": {"NumericLessThan": 3600}`. What is the fix for this session?**

<details><summary>Answer</summary>
Re-authenticate with MFA to get a fresh session token. The `aws:MultiFactorAuthAge` condition checks how many seconds ago the MFA authentication occurred. After 3600 seconds (1 hour), the condition fails and the role cannot be assumed or used. The fix for this session is to call `aws sts assume-role` again with the MFA token. The fix for recurring complaints is to increase the allowed age or use `aws sts get-session-token` with a longer duration.
</details>

7. **You run `aws cloudtrail lookup-events --lookup-attributes AttributeKey=EventName,AttributeValue=s3:PutObject`. The event appears but shows `errorCode: AccessDenied`. What CloudTrail fields tell you which policy denied it?**

<details><summary>Answer</summary>
The `errorMessage` field contains the human-readable denial reason. The `userIdentity` field shows who made the request (which role/user and session). The `requestParameters` show what resource was targeted. CloudTrail does not always identify which specific policy denied the request — that is what the policy simulator is for. Use the CloudTrail event to establish who, what, and when; use the simulator to identify the specific denying policy.
</details>

8. **You fix an IAM denial in production by adding an `Allow` statement to the boundary policy. How do you verify the fix worked without waiting for the next real operation?**

<details><summary>Answer</summary>
Run `aws iam simulate-principal-policy` with the updated policy (after attaching the new boundary) and confirm `EvalDecision: allowed`. Then, if safe to do so, re-run the original failing CLI command and confirm it succeeds. Finally, check CloudTrail (after 5-15 minutes for the event to appear) for the event with `errorCode` absent (meaning it succeeded) to confirm the fix is in production. Document the change, the verification method, and the timestamp in an incident note.
</details>

## 12. Practical assignment

1. Using the C17-LAB02 `brewbase-developer` role, simulate five actions using `aws iam simulate-principal-policy`:
   - `s3:PutObject` on `arn:aws:s3:::brewbase-menu/test.jpg`
   - `ec2:TerminateInstances` on any instance
   - `iam:CreateUser` with no resource constraint
   - `cloudtrail:LookupEvents` on `*`
   - `kms:Decrypt` on a hypothetical key ARN `arn:aws:kms:ap-south-1:123456789012:key/abc123`
2. For each result, identify the evaluation decision and which policy caused it.
3. For one denied action that you think should be allowed, propose the narrowest fix and validate it with Access Analyzer.

## 13. Lesson summary

- IAM AccessDenied can come from identity policies, resource policies (S3 buckets, KMS keys), permissions boundaries, or SCPs — use `simulate-principal-policy`, `decode-authorization-message`, and CloudTrail to locate the source
- Five common denial categories: boundary caps action, missing `iam:PassRole`, resource policy explicit deny, KMS key policy gap, condition key mismatch
- Fix denials with the narrowest change: specific action, specific resource ARN, specific condition — never `*` on sensitive actions
- KMS is the exception to the rule: even `AdministratorAccess` cannot use a CMK whose key policy does not include the calling role
- Always verify fixes with the policy simulator before applying to production, and confirm with CloudTrail after

## 14. Further learning

- [IAM Policy Troubleshooting Guide](https://docs.aws.amazon.com/IAM/latest/UserGuide/troubleshoot_policies.html) — Official troubleshooting guide with error codes and diagnostic steps
- [AWS CloudTrail User Guide — Lookup Events](https://docs.aws.amazon.com/awscloudtrail/latest/userguide/view-cloudtrail-events.html) — 90-day event history, lookup filters, and field reference
- [sts decode-authorization-message](https://docs.aws.amazon.com/cli/latest/reference/sts/decode-authorization-message.html) — CLI reference and example output
- [KMS Key Policies](https://docs.aws.amazon.com/kms/latest/developerguide/key-policies.html) — Key policy elements, key users, and the interaction with IAM policies
- [IAM Policy Simulator](https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_testing-policies.html) — Simulator API and console, context entries, and MatchedStatements interpretation
