# L27 Knowledge Check — Hints

**C17-L27 — AWS Systems Manager**

---

**Q1.** The SSM Agent does not wait for inbound connections — it *initiates* outbound contact with the SSM endpoint. How does the endpoint then reach back to run a command?

**Q2.** Three distinct service names are involved: the SSM control plane, the interactive session channel (a separate WebSocket service), and the message delivery channel for Run Command. Each needs its own endpoint.

**Q3.** Think about how the parameter is stored *at rest* in the AWS backend. One type uses KMS; the other does not. The difference matters when the value is a database password vs. a configuration string.

**Q4.** A patch baseline answers the question "which patches should be installed?" — not when or on which machines. What filters determine whether a patch is approved?

**Q5.** Think of `PatchGroup` as a selector. Patch Manager needs to know *which baseline* to apply to *which set of instances*. How does the tag value link an instance to a baseline?

**Q6.** `ssm:StartSession` is an IAM action like any other. IAM condition keys on SSM actions can reference the tags on the target EC2 instance. What condition key matches instance tags?

**Q7.** Run Command needs an SSM Agent on the instance because the commands execute on the OS. What about operations that have nothing to do with an instance OS — like promoting an RDS replica or updating a Route 53 record?

**Q8.** Instead of calling `get-parameter` for each parameter one at a time, what API call returns everything under a common prefix in one shot?
