# L12 Practical Assignment — Hints

**Hint 1 (Strategy recommendation):**
Web front end: deployed multiple times per day → trunk-based or GitHub flow. Inventory API: quarterly versioned releases to enterprise → Gitflow or at minimum explicit release branches.

**Hint 2 (Simulation):**
Create a local repository and simulate the week: `git switch -c feature/A`, commit, switch back, `git merge --no-ff`, repeat. For the hotfix: branch from main, fix, merge back, tag. `git log --oneline --graph --all` after each step.

**Hint 3 (Merge queue paragraph):**
A merge queue means each PR is tested against the current tip of main, not against the base at open time. For the web front end this eliminates a class of integration bugs. The trade-off is that slow CI makes the queue a bottleneck.
