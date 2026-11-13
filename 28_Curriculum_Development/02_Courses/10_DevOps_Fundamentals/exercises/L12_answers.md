# C10-L12 An end-to-end DevOps workflow walkthrough: knowledge check answers

1. **(b) Continuous delivery with an explicit release step.** Every change is built and tested automatically and `main` is always releasable (continuous integration and delivery), but promotion to production is a deliberate act (pushing a tag) followed by automated steps. Continuous deployment would release every passing commit with no explicit step.

2. **The smoke check against the live site caught it.** Unit tests and the build do not look at prices as customers see them. Follow-up backlog item: "add a unit test that every menu item has a numeric price" (and consider making the build fail on a missing price instead of rendering `$NaN`). The action changes the system so the same fault fails in the pull request next time.

3. **Calculation.**
   - Change lead time: first commit 08:50 to production 12:10 = **3 hours 20 minutes (200 minutes)**.
   - Time after merge: 11:20 to 12:10 = **50 minutes**. (Measuring from merge would have shown 50 minutes, hiding the 2 hours 30 minutes between first commit and merge, which is the C10-L10 bug.)
   - Detection time: 15:00 to 15:06 = **6 minutes**.
   - Recovery time: 15:00 to 15:41 = **41 minutes** (from the failed deployment to the passing smoke check after the revert).

4. **A revert keeps history intact and goes through the normal pipeline.** `git reset --hard` plus a force push rewrites history that other people have already pulled, which breaks their clones, can silently discard others' work, destroys the record of what went wrong, and typically bypasses the checks and review that protect the shared branch. A revert adds a commit that undoes the change, so the bad change and its undoing are both visible, and the revert is released via the same tag, build and deploy path.

5. **Missing mainline parent.** A merge commit has two parents, so Git cannot know which side to restore and reports an error such as "commit ... is a merge but no -m option was given". The fixed command is `git revert -m 1 <merge-commit>` (parent 1 is the branch you merged into, normally `main`).

6. **From delivery to deployment.** The practice changes from continuous delivery (explicit release) to continuous deployment (every passing change goes to production). Gains: smaller batches, shorter lead time, no release ceremony. Risks to address first: strong automated tests and checks, a fast, reliable rollback, monitoring that notices problems quickly, feature flags to decouple deployment from release, and a team agreement to stop the line when `main` is red. Without a version tag, traceability is weaker, so each deployment should still record the commit it came from.

7. **Table (examples).**
   - Step 4, CI checks: practice continuous integration (shift left); tool category CI service; evidence check runs with logs and status on the pull request.
   - Step 7, deployment: practice automated, repeatable release of a versioned artifact; tool category CD or deployment service; evidence a deployment record with time, environment and the commit or tag.
   - Step 10, blameless note: practice learning from failure; tool category document or wiki; evidence a five-line note with no names blamed and one action.

8. **Blameless means the note describes system causes and decisions, not people.** It states facts with times, which checks did not cover the problem, how it was detected and recovered, and what will change. The last line must change the system (a test, a check, a pipeline rule, a runbook) because an action like "be more careful" puts the burden back on individuals, can be repeated by anyone and prevents nothing. A concrete, owned action becomes a backlog item and is how the failure improves the next change.
