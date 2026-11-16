# C12-L05 Images, layers, tags and digests: knowledge check answers

1. **b) The digest decides which image is pulled.** When both are present the tag is kept only as text; the content is selected by the digest.

2. **b) `latest`.** It is an ordinary tag, applied by default or convention; it does not mean newest or best. `sha256:...` is a digest, `library` is a namespace and `docker.io` is a registry.

3. The **layer digest** (in the manifest) is the SHA-256 of the *compressed* layer blob as stored and transferred; the **diff ID** (in the config's `rootfs.diff_ids`, shown as `RootFS.Layers`) is the SHA-256 of the *uncompressed* tar. Layers are content-addressed, so the same bytes have the same digest and are stored once; images built on the same base reference the same layer blobs, so the base layers exist once on disk and are downloaded once.

4. `node:24-alpine` is a tag that points to an **image index**. The index lists one **manifest** per platform (and possibly attestation entries). The client picks the manifest for its platform; that manifest names one **config** blob (command, environment, diff IDs, history) and an ordered list of **layer** blobs. `--platform linux/arm64` makes the client select the arm64 manifest instead of the one for the host's own platform, so you pull arm64 content that cannot run natively on an amd64 host.

5. `grafana/grafana`: registry `docker.io`, repository `grafana/grafana`, tag `latest`, no digest. `ghcr.io/acme/orders:v3`: registry `ghcr.io`, repository `acme/orders`, tag `v3`, no digest. For `postgres:18@sha256:<hash>`, Docker pulls by the **digest**; the tag `18` is ignored for selection (it documents intent).

6. The tag `node:24-alpine` is mutable: the publisher rebuilt the image (with a newer Alpine or Node.js patch release) and moved the tag, so the same Dockerfile produced a different image. Ways to be reproducible: pin the base by digest (`node:24-alpine@sha256:...`), refreshed by automation such as Renovate or Dependabot; mirror the base image into your own registry and reference your copy; record the digest of every image you build and deploy; tag your own images uniquely per build.

7. Checks: who publishes it and is the account verified or a known organisation; is a source repository and Dockerfile linked and does the image match it; when was it last updated and is it rebuilt for security fixes; does it have provenance, signatures or an SBOM; what is inside (`docker image history --no-trunc`, dive, a vulnerability scan) and is it unusually large or does it run as root; is the licence acceptable; "faster" claims measured against the official image. Use instead the Docker Official `redis` image or the upstream `valkey/valkey` image and tune its configuration yourself.

8. (a) `docker buildx imagetools inspect alpine | awk '/^Digest:/ {print $2}'`. (b) `docker pull alpine@sha256:<that digest>`. (c) `docker tag alpine copy:1`, then `docker image inspect --format '{{.Id}}' alpine copy:1` shows the same ID twice (or `docker image ls` shows one IMAGE ID for both names).

9. A pipeline that starts many jobs at 10:00 pulls many images from the same shared IP address (NAT, runner pool), which exhausts the anonymous Docker Hub allowance (100 pulls per 6 hours at the time of writing) and returns `toomanyrequests`. Remedies: authenticate pulls with a free account or an access token in CI; run a pull-through cache or registry mirror; copy the base images you use into your own registry; pull from another registry where available; reduce pulls by caching layers on runners.
