# C17-L05 — Troubleshooting: five IAM denials: Knowledge Check Answers

**Q1:** You receive `AccessDenied` on `s3:PutObject`. The IAM policy allows `s3:*` on `arn:aws:s3:::brewbase-menu/*`. Where do you look next?

**A1:** Check: (1) the S3 bucket policy for an explicit deny statement (e.g. `aws:SecureTransport: false` deny); (2) any permissions boundary on the calling role with `MatchedStatements` in the simulator; (3) SCPs if in an Organization. Run `aws iam simulate-principal-policy` and check `EvalDecision` and `MatchedStatements[*].SourcePolicyType`.

---

**Q2:** The error message is "not authorized to perform: iam:PassRole on resource: arn:aws:iam::123456789012:role/brewbase-instance-role". You are trying to launch an EC2 instance. What is the exact fix?

**A2:** Add an IAM statement to the calling identity's policy: `{"Effect":"Allow","Action":"iam:PassRole","Resource":"arn:aws:iam::123456789012:role/brewbase-instance-role","Condition":{"StringEquals":{"iam:PassedToService":"ec2.amazonaws.com"}}}`. Scope to the specific role ARN and add the `iam:PassedToService` condition to prevent passing the role to any other service.

---

**Q3:** A bucket policy denies `s3:PutObject` when `aws:SecureTransport: false`. The developer's CLI command uses HTTPS by default. What could still cause the deny?

**A3:** The developer may have explicitly passed `--no-verify-ssl` or set the `AWS_CA_BUNDLE` environment variable incorrectly. Also, `aws:SecureTransport` checks the transport protocol, not certificate validity — if the request uses HTTP rather than HTTPS for any reason (unusual for the CLI), it is false. The most common cause is a misconfigured proxy that downgrades HTTPS to HTTP.

---

**Q4:** A Lambda function with `AdministratorAccess` policy tries to decrypt data with a KMS CMK. The KMS call returns `AccessDenied`. Why?

**A4:** KMS CMKs require both an IAM policy AND a key policy that includes the calling principal. `AdministratorAccess` grants IAM permissions for all services, but KMS is an exception: even admin access cannot use a CMK whose key policy does not list the calling role or account. The fix is to add the Lambda execution role ARN to the key policy's `Key users` section.

---

**Q5:** What is `sts:DecodeAuthorizationMessage` and when do you use it?

**A5:** `sts:DecodeAuthorizationMessage` decodes the base64-encoded error message embedded in some `AccessDenied` responses. The decoded message contains the full policy evaluation context — which policies were evaluated, which statement denied the request, and the request details. Use it immediately when you receive a `Client.UnauthorizedOperation` or `AccessDenied` error that includes an `encoded message` field. The calling identity needs `sts:DecodeAuthorizationMessage` permission to run the command.

---

**Q6:** A developer's MFA-protected role session fails 90 minutes after sign-in. The trust policy condition is `"aws:MultiFactorAuthAge": {"NumericLessThan": 3600}`. What is the fix for this session?

**A6:** Re-authenticate with MFA to get a fresh session token. The `aws:MultiFactorAuthAge` condition checks how many seconds ago the MFA authentication occurred. After 3600 seconds (1 hour), the condition fails and the role cannot be assumed or used. The fix for this session is to call `aws sts assume-role` again with the MFA token. The fix for recurring complaints is to increase the allowed age or use `aws sts get-session-token` with a longer duration.

---

**Q7:** You run `aws cloudtrail lookup-events --lookup-attributes AttributeKey=EventName,AttributeValue=s3:PutObject`. The event appears but shows `errorCode: AccessDenied`. What CloudTrail fields tell you which policy denied it?

**A7:** The `errorMessage` field contains the human-readable denial reason. The `userIdentity` field shows who made the request (which role/user and session). The `requestParameters` show what resource was targeted. CloudTrail does not always identify which specific policy denied the request — that is what the policy simulator is for. Use the CloudTrail event to establish who, what, and when; use the simulator to identify the specific denying policy.

---

**Q8:** You fix an IAM denial in production by adding an `Allow` statement to the boundary policy. How do you verify the fix worked without waiting for the next real operation?

**A8:** Run `aws iam simulate-principal-policy` with the updated policy (after attaching the new boundary) and confirm `EvalDecision: allowed`. Then, if safe to do so, re-run the original failing CLI command and confirm it succeeds. Finally, check CloudTrail (after 5-15 minutes for the event to appear) for the event with `errorCode` absent (meaning it succeeded) to confirm the fix is in production. Document the change, the verification method, and the timestamp in an incident note.
