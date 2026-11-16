# C12-LAB05 Take an image apart

> Lesson: [C12-L05 Images, layers, tags and digests](../../lessons/L05_Images_Layers_Tags_And_Digests.md) · Tier: `local-containers` · Cost: free · About 45 to 60 minutes · Status: draft

## Objective

Read image references the way Docker does; take `node:24-alpine` apart (index, platform manifests, layers); pull by digest; prove that a derived image shares its base layers and that a re-tag is the same image; explain why tags move and digests do not.

## Environment and cost

**Part A** needs Python 3.8+ and Bash only. **Part B** needs Docker Engine usable by your user and internet access to Docker Hub (it pulls `node:24-alpine` for `linux/amd64`, roughly the size of a small runtime image; mind the pull limits, lesson section 4.8). Free. If your host is arm64, the lab still pulls the amd64 platform explicitly for counting layers; you will not run it.

**Honest status:** Part A (`imageref.py`, its self-test and the Part A checks) was run and verified by the author. Part B was **not** run (no Docker host); the commands follow documented behaviour. The lab does not pull postgres or a second platform image to keep it light: the arm64 digest is read from the index, and pulling it is a stretch goal.

## Prerequisites

C12-L05 read; C12-L03 (manifests and digests); C12-L04.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Docker Engine with Buildx | current stable | `docker buildx imagetools` reads indexes without pulling |
| Python 3 | 3.8+ | parser and JSON handling |
| dive | optional | per-layer browsing, step 9 |
| node:24-alpine | tag; check Docker Hub for the current LTS | override with `NODE_IMAGE` |

## What you will build (sketch)

```text
Part A:  7 references  ->  registry|repository|tag|digest   (checked by imageref.py)
Part B:  node:24-alpine -> index digest -> amd64 manifest / arm64 manifest
         node (N layers) -> c12-lab05:derived (N+1 layers, first N identical)
         node:24-alpine -> c12-lab05:copy (same image ID)
```

## Steps

**Part A (no Docker)**

1. `bash setup.sh`, then open `~/c12-lab05/refs.txt`.
2. For each of the seven references write the normalised form in `answers.txt` as `ref_N=registry|repository|tag|digest`. Examples of the format: `ref_1` for `nginx` is `docker.io|library/nginx|latest|` (note the trailing bar for the empty digest).
3. Check yourself: `python3 ~/c12-lab05/imageref.py <reference>` prints the normalised form; `python3 ~/c12-lab05/imageref.py --selftest` runs the tests. Decide first, then check.

**Part B (Docker host)**

4. Pull the amd64 platform and read the index:
   ```bash
   docker pull --platform linux/amd64 node:24-alpine
   docker buildx imagetools inspect node:24-alpine
   docker buildx imagetools inspect --raw node:24-alpine | jq '.manifests[] | {platform, digest}'
   ```
   Record `b_index_digest` (the `Digest:` of the whole image), `b_amd64_digest` and `b_arm64_digest` (the `linux/amd64` and `linux/arm64` entries; ignore `unknown/unknown` attestation entries).
5. Pull by digest: `docker pull node@<b_index_digest>`; run `docker image ls --digests node`. Confirm the pulled digest equals the index digest.
6. Count layers: `docker image inspect node:24-alpine --format '{{len .RootFS.Layers}}'`. Record `b_layers_amd64`.
7. Build the derived image and compare:
   ```bash
   docker build -f ~/c12-lab05/Dockerfile.derived -t c12-lab05:derived ~/c12-lab05
   ~/c12-lab05/compare_layers.sh node:24-alpine c12-lab05:derived
   ```
   Expected shape: `base_layers=N derived_layers=N+1 shared_prefix=N`. Record `b_derived_extra_layers` (1) and `b_shared_layers` (N).
8. Re-tag and compare IDs: `docker tag node:24-alpine c12-lab05:copy`, then `docker image inspect --format '{{.Id}}'` on both. Record `b_retag_same_id=yes` if equal.
9. Optional: `dive node:24-alpine` (or `CI=true dive c12-lab05:derived`) and find the layer that holds the Node.js runtime.
10. Write `~/c12-lab05/explain.md` (120 to 220 words), as in the lesson assignment. It must mention digest, tag and Bitnami.
11. `bash check.sh`, then `bash cleanup.sh` and `bash check.sh --cleaned`.

`bash solution.sh` performs everything; use it after your own attempt.

## Validation

`check.sh` runs the parser self-test, recomputes the normalisation of `refs.txt` and compares each `ref_N`, checks `explain.md` (word count and the three terms). For Part B it checks the digest format, that amd64 and arm64 digests differ from each other and from the index digest, that the re-tag has the same ID, that the derived image adds at least one layer and shares all the base layers, and (if the images exist locally) that your layer counts equal the live ones. Without Docker, Part B prints `SKIP`; `REQUIRE_DOCKER=1` makes that a failure.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `toomanyrequests` | pull limit | `docker login`; wait; see lesson 7.8 |
| `manifest unknown` | tag no longer exists | set `NODE_IMAGE` to the current LTS Alpine tag |
| `b_arm64_digest` empty | the image has no arm64 build, or the filter matched an attestation | read the raw JSON and pick the `linux/arm64` platform entry |
| `shared_prefix` smaller than `base_layers` | the derived image was built from a different base (another tag or platform) | build with `--build-arg BASE=<the same image>` |
| `docker image inspect` shows a different layer count than you expect | the host pulled another platform last | `docker pull --platform linux/amd64 node:24-alpine`, then re-count |
| `buildx: unknown command` | Buildx plugin missing | install `docker-buildx-plugin` (C12-L01) |

## Cleanup

`bash cleanup.sh` removes `c12-lab05:derived`, `c12-lab05:copy` and `~/c12-lab05`. The pulled `node` image stays; remove it with `docker image rm node:24-alpine` if you wish.

## Stretch goals

- Pull the arm64 platform with `docker pull --platform linux/arm64 node:24-alpine`, inspect `Architecture`, and try to run it; explain the `exec format error` (then pull amd64 again).
- Compare `docker image history --no-trunc` of the base and derived images and identify the step that added the layer.
- Repeat the lab with `postgres:18` and compare the number of layers and platforms.
- Run the rate-limit check from lesson section 7.8 and note your own limit and remaining count.
