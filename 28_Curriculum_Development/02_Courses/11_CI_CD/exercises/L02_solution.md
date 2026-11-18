# C11-L02 GitHub Actions fundamentals: reference solution and marking notes

The reference files are `labs/LAB02_A_First_Workflow_On_Brewbase/files/solution_hello.yml` (the two-job workflow of the lab) and `files/solution_skeleton.yml` (the assignment). `solution.sh` installs both into the practice repository. Both pass `actionlint` 1.7.12 and the lab's `check_workflow.py`; neither was run on GitHub during authoring.

## Key points of `solution_skeleton.yml`

- `on:` has `push` (branches `main`), `pull_request` and `workflow_dispatch` with a `choice` input `reason`.
- Workflow-level `permissions: contents: read`, `concurrency` with group `${{ github.workflow }}-${{ github.ref }}` and `cancel-in-progress: true`, and `defaults.run.shell: bash`.
- `lint-workflows` checks out the code and runs the pinned actionlint container image.
- `version` writes `build_version=0.1.0+<7-char SHA>` to `$GITHUB_OUTPUT`, exposes it as a job output, and appends a Markdown line to `$GITHUB_STEP_SUMMARY`. It does not need to check out the code.
- `report` has `needs: [lint-workflows, version]` and prints values that arrived through `env:`.

## Marking

- **Structure (automatic):** `check.sh` passes: events, permissions, needs, outputs, no `set-output`, pinned versions, the compute step produces the expected line, the skeleton has concurrency, a step summary and an actionlint step.
- **Hosted evidence (manual):** `RUNS.md` has a URL for a green run whose graph shows `report` after the other two jobs, and for a run broken on purpose that failed in `lint-workflows` (or was rejected by GitHub with a workflow error); the summary page shows the version line; two quick pushes to one branch show a cancelled older run.
- **Understanding:** the learner's sentence about **Set up job** should mention the runner image or the token permissions (for example: "the token had Contents: read and Metadata: read only, which matches my permissions block").

## Common deductions

- `${{ ... }}` of event data placed directly in a `run:` script (injection risk): ask for the `env:` form.
- `ubuntu-latest` or `@main` references: ask for a named image and versions.
- A `permissions` block missing, or `write-all`: ask for least privilege.
- A job summary written only to the log: the summary file is separate from the log.
