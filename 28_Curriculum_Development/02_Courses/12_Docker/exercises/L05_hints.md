# C12-L05 Take an image apart: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: expanding a reference by hand</summary>

Work in this order: (1) cut off `@sha256:...` as the digest; (2) the tag is whatever follows the last `:` that comes after the last `/`; (3) look at the first path component: if it contains `.` or `:` or is `localhost`, it is the registry, otherwise the registry is `docker.io`; (4) on `docker.io`, a name with no `/` becomes `library/<name>`; (5) if there is neither tag nor digest, the tag is `latest`.
</details>

<details>
<summary>Hint 2: the output format</summary>

Write `registry|repository|tag|digest`. When the digest is empty the line ends with a bar; when the tag is empty (digest only) there are two bars in a row. Example: `ref_1=docker.io|library/nginx|latest|`.
</details>

<details>
<summary>Hint 3: localhost:5000/team/api:dev</summary>

The first component is `localhost:5000`. It is a registry because it contains a colon (and is `localhost`). The tag is `dev` because the last colon comes after the last slash. Do not confuse the port colon with the tag colon.
</details>

<details>
<summary>Hint 4: the digests of the platforms</summary>

`docker buildx imagetools inspect --raw node:24-alpine | jq '.manifests[] | {platform, digest}'` prints one object per entry. Pick the one whose platform has `os` `linux` and `architecture` `amd64`, then the one with `arm64`. Entries whose platform is `unknown/unknown` are attestations, not images. The top-level `Digest:` line of the non-raw output is the index digest.
</details>

<details>
<summary>Hint 5: shared layers</summary>

`docker image inspect --format '{{json .RootFS.Layers}}' IMAGE` lists diff IDs in order. The derived image's list starts with exactly the base image's list and adds one entry. `compare_layers.sh` does the comparison for you; the number of identical leading entries is `b_shared_layers`.
</details>

<details>
<summary>Hint 6: the explanation</summary>

Cover four points in order: why tags can point to the same content (a tag is a name; one image can have several); why a digest is immutable (hash of the bytes); which reference you would use for production (tag plus digest, refreshed automatically); and your acceptance criteria and the PostgreSQL decision (official upstream `postgres`, not Bitnami).
</details>
