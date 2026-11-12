# C06-LAB16 Bump versions across a repository of YAML

> Lesson: [C06-L16 Editing YAML safely with yq](../../lessons/L16_Editing_YAML_Safely_With_Yq.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Status: draft (scripts pass `bash -n` and ShellCheck and the Python verifier was run on a hand-edited copy of the repository; yq was not available on the authoring machine, so `solution.sh` and `check.sh` have **not** been run end to end yet - CI on Ubuntu 24.04 is the first full run)

## Objective

Write `bump.sh`, which uses yq to make three kinds of change across a small Brewbase repository - bump the orders-api image tag, remove the obsolete Compose `version` key, move GitHub actions to current majors - and writes nothing at all if any file fails validation.

## Environment and cost

ubu1 or rocky1. Free. `setup.sh` installs yamllint and PyYAML from the distribution, and **mikefarah yq v4.44.3** from the project's official GitHub release when no yq v4 is present (it downloads the binary and the release's checksum files and verifies the SHA-256 before installing to `/usr/local/bin`). Work directory `~/c06-lab16`.

## Prerequisites

C06-L16 sections 4 and 7; C06-L08 for temporary directories and traps.

## Tools and versions

| Tool | Version written against |
|---|---|
| yq (mikefarah, Go) | v4.44.3 (pinned in `setup.sh`) |
| yamllint | 1.33 (Ubuntu 24.04) |
| PyYAML | 6.0 (checker) |

## What you start with

```text
~/c06-lab16/
├── action-majors.yaml               action -> target major (data, not code)
└── repo/
    ├── compose.yaml                  orders, menu, db services; version key; a decoy RELEASE_NOTE variable
    ├── compose.prod.yaml             orders override with an inline comment; version key
    ├── k8s/orders.yaml               Deployment (init container + app + sidecar) and Service, two documents
    ├── k8s/menu.yaml                 nothing to change here
    └── .github/workflows/ci.yml, release.yml   old action majors, a third-party action
```

## The specification

`bump.sh REPO_DIR NEW_TAG [MAJORS_FILE]` (default `action-majors.yaml`):

1. Checks that mikefarah yq v4 is installed and `NEW_TAG` looks like `1.5.0`; otherwise exit 2.
2. Validates every `*.yaml`/`*.yml` file (yq parses it and `yamllint -d relaxed` reports no errors); if anything fails, exit 1 and change nothing.
3. On a **copy** of the repository:
   - every key named `image` whose string value starts with `brewbase/orders-api:` gets the new tag - other keys mentioning the same text, and other images, stay as they are;
   - top-level `version` is deleted from `compose*.yaml` files;
   - every `uses: ACTION@vN` in workflows whose ACTION is listed in the mapping file becomes `ACTION@<major from the file>`; unlisted actions stay.
4. Validates the copy again; on failure exit 1, write nothing.
5. Copies back only files that changed. Leaves no `.bak` or temporary files.

## Steps

1. `bash setup.sh`; `yq --version`.
2. Explore read-only: `yq '.. | select(key == "image")' repo/compose.yaml repo/k8s/orders.yaml`, `yq '.jobs[].steps[].uses' repo/.github/workflows/ci.yml`.
3. Build each update on the command line **without** `-i`, check the output, then add `-i` on a scratch copy.
4. Write `bump.sh` (lesson section 4.8 is the outline). Run it on a copy: `cp -a repo /tmp/r && ./bump.sh /tmp/r 1.5.0 && diff -ru repo /tmp/r`.
5. `bash check.sh` from the lab folder.

## Validation

`check.sh` runs your script three times on fresh copies: a normal bump to 1.6.0 (then `files/verify.py` checks every value, that `k8s/menu.yaml` is byte-identical, that the Service document survived, and that comments in untouched sections are still there), the same bump again (nothing may change), and a repository with an extra file containing a TAB (non-zero exit and no file changed). It also runs ShellCheck on `bump.sh`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `RELEASE_NOTE` changed | Text-based selection | Select by `key == "image"` |
| Service missing from `k8s/orders.yaml` | `select()` outside the update with `-i` | `(select(...) \| .path) = ...` |
| `docker/build-push-action` changed | Pattern too broad | Only actions listed in the mapping, anchored with `^ACTION@` |
| Error about `test` on a map | `test()` reached non-string nodes | `select(tag == "!!str")` first |
| Second run changes files | Formatting not stable, or edits applied to originals | Compare files before copying back; edit a copy |
| Header comment of `compose.yaml` disappeared | It was attached to `version`, which you deleted | Acceptable here (the checker does not require it); in real repositories re-add it - section 4.7 |

## Cleanup

`bash cleanup.sh`; `bash check.sh --cleaned`. yq stays installed in `/usr/local/bin` (remove it with `sudo rm /usr/local/bin/yq` if you want).

## Stretch goals

- Add `--dry-run`, which prints `diff -u` for every file that would change and writes nothing.
- Validate Compose files with `docker compose -f FILE config -q` when Docker is installed (C10), and workflows with `actionlint`.
- Read the target majors from a real source (the GitHub API's latest release of each action) and record them in the mapping file - with a human review step.
