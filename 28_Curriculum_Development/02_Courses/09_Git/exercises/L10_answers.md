# L10 Knowledge Check — Answers

1. **b** — An annotated tag is a full Git object with its own metadata. A lightweight tag is just a named pointer (like a branch that never moves).
2. **b** — Adding an optional parameter is a backwards-compatible new feature: MINOR bump.
3. **c** — `feat!:` signals a breaking change regardless of the commit type being `feat`. The `!` triggers a MAJOR bump.
4. **b** — `git push origin --tags` pushes every tag in the local repository, including draft, testing or personal tags you did not intend to publish.
5. **c** — Fix on the release branch, tag v1.3.1 there, then cherry-pick to main so main also has the fix.
6. `git tag -a v2.0.0 -m "Major release: redesigned API"`
7. `v1.2.0`: nearest annotated tag. `5`: commits since that tag. `g`: git prefix. `abc1234`: current commit hash. This describes HEAD as being 5 commits ahead of v1.2.0.
8. `git tag -d v1.0.0-rc.1 && git push origin :refs/tags/v1.0.0-rc.1`
