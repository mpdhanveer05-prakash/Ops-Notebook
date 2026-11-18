# C11-L04 Reproducible builds and container images in CI: knowledge check answers

1. **c.** Tags allow letters, digits, underscore, period and hyphen, must not start with a period or hyphen, and are at most 128 characters. `+` (a) and `/` (d) are not allowed; `-rc1` (b) starts with a hyphen.

2. **b.** A digest is the hash of one manifest and cannot be reassigned. Tags are the movable names (a). Adding a tag does not change the digest (c). Every OCI registry has digests (d).

3. On Monday `latest` pointed at image X; on Tuesday someone pushed image Y under the same name, and the registry kept the name but not the old mapping, so X had no name. A deployment that stores only `latest` cannot say what ran before or return to it. Record the **digest** (`orders-api@sha256:...`) of every release in the release notes and deploy files, plus the commit SHA from the label, so rollback is "deploy the previous digest".

4. `v1.4.0` receives `1.4.0`, `1.4`, `1` and `sha-<7 chars>` (the lab script's policy; the workflow's metadata configuration produces `1.4.0`, `1.4` and the SHA tag). `v2.0.0-rc.1` receives only `2.0.0-rc.1` and the SHA tag. A pre-release must not move the stable `2.0` and `2` tags, because consumers following those tags would suddenly receive an unfinished release.

5. ```yaml
   permissions:
     contents: read
   jobs:
     image:
       permissions:
         contents: read
         packages: write
   ```
   Log in with `docker/login-action` using `username: ${{ github.actor }}` and `password: ${{ secrets.GITHUB_TOKEN }}`; no stored secret is needed.

6. Not inconsistent. The top-level digest is the digest of the **index**; each platform has its own image manifest digest. Deploy by the index digest (`sha256:AAA...`), which lets each machine pull the right platform. The workflow output `digest` is the index digest, so it matches the top-level line.

7. Immediate: authenticate the pulls (a read-only Docker Hub token as a secret and `docker/login-action`), and re-run later or reduce parallel jobs. Structural: put a pull-through cache or proxy repository (for example Nexus) between CI and Docker Hub, and use the build cache so base layers are not pulled every time. (Limits at the time of writing: 100 anonymous and 200 authenticated pulls per 6 hours.)

8. Examples: dependency versions (lock file and `npm ci`); runner or toolchain version (named image and version, or a pinned build container); base image content behind a tag (pin by digest); leftover files or environment (clean workspace, ephemeral runner); network content (proxy repository, checksums); embedded timestamps (inject versions, avoid `now`).

9. Docker Hub Automated Builds is deprecated, with access until 1 April 2027. Reasons against registry-side builds: they cannot gate on your tests or scans before publishing; they do not use your runners, caches, secrets or private network; they build separately from the commit the pipeline tested, so "build once" is lost; and they tie your process to one vendor feature that is being withdrawn.
