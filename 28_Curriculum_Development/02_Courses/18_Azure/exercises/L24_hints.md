---
lesson: C18-L24
type: hints
---

# L24 Hints — Troubleshooting: what changed and why did nobody get alerted?

**Q1 hint:** Activity Log entries are retained for how many days by default? What Azure service must be configured to retain them longer?

**Q2 hint:** An alert that is correctly configured but not firing could have two failure points: the alert rule itself (is it enabled? does it target the right scope?) and the action group (does it have working notification channels?).

**Q3 hint:** Think of the Activity Log as a "who did what" log and Resource Graph change history as a "what changed" diff. Which would you use to find out that a specific NSG rule's priority was changed from 200 to 100?

**Q4 hint:** When a firewall rule was removed but errors continue after restoration, what else might have changed at the same time? Where would you look for other changes made within the same time window?
