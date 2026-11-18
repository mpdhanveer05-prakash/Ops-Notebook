# C11-L04 Reproducible builds and container images in CI: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: finding the base image digest</summary>

`docker buildx imagetools inspect node:24-slim` prints the index digest on its `Digest:` line. Write the Dockerfile line as `FROM node:24-slim@sha256:<digest> AS deps` (the tag is ignored when a digest is present, but it documents the intent). Do it for both stages. Updating means repeating the lookup, which is why teams let a dependency bot do it.
</details>

<details>
<summary>Hint 2: comparing two builds</summary>

Build the same commit twice with different local tags, run each with `docker run --rm -p ... ` and `curl /version`, and compare `find /app -type f | sort` output with `diff`. Identical lists and identical `/version` show practical reproducibility; the image digests will normally differ (timestamps and layer metadata), which is why the lesson separates behaviour from bit-for-bit identity.
</details>

<details>
<summary>Hint 3: pushing a tag for the release</summary>

`git tag v0.1.0 && git push origin v0.1.0`. The workflow trigger `tags: ["v*.*.*"]` matches it. For `v0.2.0-rc.1` the pattern also matches because `*` matches any characters except `/`. Check the tags in the package page; the pre-release must not receive `0.2`.
</details>

<details>
<summary>Hint 4: the rollback drill</summary>

`docker buildx imagetools create --tag ghcr.io/<owner>/orders-api:production-candidate ghcr.io/<owner>/orders-api@sha256:<v0.1.0 digest>` and then `imagetools inspect` the new tag: its `Digest:` must equal the one you used. No workflow run should exist for this action.
</details>

<details>
<summary>Hint 5: Docker Hub login without leaking the token</summary>

Add `docker/login-action@v4` (without a `registry` input it targets Docker Hub) with `username: ${{ secrets.DOCKERHUB_USERNAME }}` and `password: ${{ secrets.DOCKERHUB_TOKEN }}` before the build step, and create both secrets in the repository settings. Use an access token with read-only scope, never your password.
</details>
