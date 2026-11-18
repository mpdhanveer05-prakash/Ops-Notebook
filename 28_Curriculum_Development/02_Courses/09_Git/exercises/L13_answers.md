# L13 Knowledge Check — Answers

1. **b** — Rulesets can apply to multiple branches via glob patterns (e.g. `release/*`) and offer more granular controls than classic branch protection rules. Classic rules are per-branch only.
2. **b** — CODEOWNERS auto-requests the named team as reviewers when a matching file is changed in a PR. It does not restrict who can commit.
3. **c** — All three settings are required: `gpg.format ssh` tells Git to use SSH, `user.signingKey` specifies which key, and `commit.gpgsign true` turns on automatic signing.
4. **c** — GitHub requires the SSH key to be registered as a "Signing Key" specifically, not as an "Authentication Key". An authentication key allows SSH access to push; a signing key allows signature verification for commits.
5. **b** — The template pre-fills the description box. It does not enforce any section content; it is a convenience, not a form validator.
6. `/config/secrets/   @security-team`
7. The protection is "Require pull request reviews" and/or "Restrict who can push directly". The developer should create a feature branch, push it, and open a pull request for review.
8. `git config --global gpg.format ssh` && `git config --global user.signingKey ~/.ssh/id_ed25519.pub` && `git config --global commit.gpgsign true`
