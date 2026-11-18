# C13-L01 Why infrastructure as code: knowledge check answers

1. **b.** Drift is the gap between the described (or last known) state and reality. (a) is a non-idempotent script, (c) is provider churn, (d) is a capacity problem; none of them is drift.

2. **c.** Packer builds machine images. Ansible configures running machines, Terraform provisions resources, Argo CD keeps a Kubernetes cluster equal to Git.

3. The second run fails at `mkdir` and `docker network create`, but the `echo >>` still runs and appends a duplicate line, so the system is half-changed and different from both the "clean" and the "first run" state. A clean failure changes nothing, so you know where you are. A declarative tool compares the described end result with the real state and does only the difference; if nothing differs it does nothing (idempotence), so re-running is safe.

4. The scheduled or pre-merge `plan` refreshes real state, sees that port 22 is open to the internet while the code says closed, and reports a change to make (the tool would "fix" it) or, with `-refresh-only`, reports the difference as drift. The team can **revert** (apply the code so the port is closed again) or **adopt** (edit the code to match, with review, if the rule was needed). Either way the decision is recorded in Git. Credit also naming who made the change via the provider audit log.

5. Model answer: Terraform was open source (MPL 2.0) only up to version 1.5.x; since August 2023 it is under the Business Source License, which is source-available and restricts use in products that compete with HashiCorp's. The community forked the last MPL code as OpenTofu, now under the Linux Foundation and a CNCF sandbox project, which keeps MPL 2.0. A company that only manages its own infrastructure may normally keep using Terraform, so the effect is mostly governance and long-term risk, not a day-one ban; legal advice decides edge cases.

6. **c.** Ansible configures software inside machines. (a) describes GitOps, (b) is provisioning, (d) is wrong: Packer builds images and "apply a plan" belongs to Terraform/OpenTofu.

7. Idempotence: applying the same description again changes nothing. It makes scheduled runs and re-runs after a failure safe, because a satisfied description produces no actions; a nonzero difference in a scheduled run is a signal (drift) rather than noise.

8. Model answer: learn either; the core language, workflow and state concepts are shared, so the skill transfers. Reasons: (1) most job postings and tutorials still say Terraform, and OpenTofu runs the same configurations; (2) OpenTofu is MPL licensed and community governed, which some employers prefer. Watch for features that exist in only one tool (for example OpenTofu state encryption or HCP Terraform Stacks) and for version differences, and pin the tool version.
