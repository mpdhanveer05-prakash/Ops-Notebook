---
lesson: C18-L18
type: hints
---

# L18 Hints — Container Registry and Container Apps

**Q1 hint:** Which ACR tier adds private endpoints? Which adds geo-replication? Map those features to Brewbase's requirements.

**Q2 hint:** A revision failure can be at the provisioning layer (the replica never started) or the application layer (the container crashed). Which command shows provisioning state? Which shows application logs?

**Q3 hint:** Traffic weights are integers that sum to 100. A new revision receiving 10% traffic gets approximately 1 in 10 requests. What monitoring would you check to decide whether to increase the weight?

**Q4 hint:** What is the minimum role needed to pull (not push) from ACR? Where is this role assigned — on the registry, a repository, or a specific image?
