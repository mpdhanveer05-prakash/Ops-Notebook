# C12-L05 Take an image apart: reference solution and marking notes

`labs/LAB05_Take_An_Image_Apart/solution.sh` fills `answers.txt` and `explain.md`. Part A is deterministic; Part B values depend on the registry at the time you run it, so only their shape and relationships are checked.

## Part A: expected normalisation

| N | Reference | Expected |
|---|---|---|
| 1 | `nginx` | `docker.io\|library/nginx\|latest\|` |
| 2 | `nginx:1.27` | `docker.io\|library/nginx\|1.27\|` |
| 3 | `grafana/grafana` | `docker.io\|grafana/grafana\|latest\|` |
| 4 | `ghcr.io/acme/orders:v3` | `ghcr.io\|acme/orders\|v3\|` |
| 5 | `localhost:5000/team/api:dev` | `localhost:5000\|team/api\|dev\|` |
| 6 | `registry.example.com:8443/a/b/c@sha256:<D>` | `registry.example.com:8443\|a/b/c\|\|sha256:<D>` |
| 7 | `postgres:18@sha256:<D>` | `docker.io\|library/postgres\|18\|sha256:<D>` (pulled by digest; the tag is ignored) |

`<D>` is the illustrative digest that `setup.sh` generates (the SHA-256 of a fixed phrase). It is not the digest of a real image.

## Part B: relationships that must hold

| Key | Expected |
|---|---|
| `b_index_digest` | `sha256:` + 64 hex; the digest of the whole multi-platform image |
| `b_amd64_digest`, `b_arm64_digest` | two different `sha256:` digests, each different from the index digest |
| `b_layers_amd64` | the number of diff IDs of the amd64 image (varies by release) |
| `b_derived_extra_layers` | 1 (one `RUN` step) |
| `b_shared_layers` | equal to `b_layers_amd64` (all base layers are the leading layers of the derived image) |
| `b_retag_same_id` | `yes` |

## Marking explain.md (120 to 220 words)

| Point | A good answer says |
|---|---|
| Same content, two tags | A tag is a name pointing at an image; several names may point at one image (`docker tag`, or a registry pointing tags at one manifest) |
| Immutability | A digest is the SHA-256 of exact bytes; different bytes cannot have the same digest |
| Production reference | Tag plus digest, refreshed by automation; tag documents intent, digest pins content; rollback by digest |
| Criteria | Source and publisher, update cadence and provenance, size and contents; licence |
| PostgreSQL | The official upstream `postgres` image (or another maintained source) rather than Bitnami, whose versioned images moved to unpatched `bitnamilegacy` in 2025 |

## Common deductions

- Saying `latest` means the newest image.
- Treating the tag as decisive when a digest is present.
- Confusing the index digest with a platform manifest digest, or counting attestation entries as platforms.
- Quoting the pull limits from the lesson as if permanent instead of checking the current policy.
- Claiming Part B results without Docker (the checker prints SKIP).
