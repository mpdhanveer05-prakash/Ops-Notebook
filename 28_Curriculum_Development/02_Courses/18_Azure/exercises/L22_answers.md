---
lesson: C18-L22
type: answers
---

# L22 Answers — Defender for Cloud and security posture

**Q1.** What does Secure Score measure and what is a "security control"?

Secure Score is a percentage from 0 to 100 that reflects how well an Azure subscription follows Defender for Cloud's security recommendations. A security control is a logical group of related recommendations (such as "Enable MFA" or "Remediate vulnerabilities"). Each control has a maximum score contribution; completing all recommendations in a control awards its full points. Subscriptions with higher Secure Scores have fewer high-impact security gaps.

**Q2.** Brewbase uses the foundational CSPM (free tier). A developer notices a recommendation to "Enable Microsoft Defender for Servers." Should they enable it? What is the cost implication?

Enabling Defender for Servers (a paid plan) is not required for the foundational CSPM features, which are free. Defender for Servers adds JIT VM access, file integrity monitoring, and threat detection. The cost is per server per hour (approximately $15/server/month). Brewbase should enable it for production VMs handling customer data but can skip it for short-lived dev/test VMs.

**Q3.** What is Prowler and how is it used alongside Defender for Cloud?

Prowler is an open-source security scanner for cloud environments. It runs checks against Azure (and other cloud providers) using the Entra ID permissions of the identity running it. Unlike Defender for Cloud, Prowler is provider-agnostic and can be run in CI pipelines without enabling a paid Azure service. Brewbase uses Prowler in pull request pipelines to catch IAM and configuration regressions before they reach production.

**Q4.** A Defender for Cloud recommendation shows "Completed" but the resource configuration has reverted. Why might this happen?

Defender for Cloud recommendations are evaluated periodically (typically every 24 hours for most checks). If a resource was remediated but the configuration was subsequently changed by another process (such as infrastructure-as-code that does not include the security setting), Defender for Cloud will re-flag the resource on the next evaluation cycle, returning the recommendation to "Active."
