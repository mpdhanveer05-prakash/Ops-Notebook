---
lesson: C18-L15
type: hints
---

# L15 Hints — Troubleshooting boot, storage, and database access failures

**Q1 hint:** Boot diagnostics screenshots require the VM to boot far enough to send video. What does the serial console give you that a screenshot cannot?

**Q2 hint:** Run `blkid` on the VM. What field does it show for each device? What does the `nofail` mount option do when the referenced device is absent?

**Q3 hint:** A 403 from Azure Storage can come from two distinct layers: RBAC and the network firewall. Which check happens first? Does having the correct role bypass the network firewall?

**Q4 hint:** PostgreSQL returns `FATAL: password authentication failed` even for connection attempts that never reach the authentication layer when access is denied at the server level. Where in the connection flow could a Flexible Server firewall block traffic?
