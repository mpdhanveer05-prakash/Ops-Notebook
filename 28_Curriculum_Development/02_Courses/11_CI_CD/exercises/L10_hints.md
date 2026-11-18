# C11-L10 Three pipelines, three silent failures: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the GitHub Actions workflow never triggers on pull requests</summary>

Check the `on:` block. Two common issues: the trigger only lists `push: branches: [main]` and omits `pull_request:`, so PRs from feature branches never trigger it. Second issue: `paths:` filters that exclude the files actually changed. Run `actionlint` on the workflow — it will flag syntax errors and undefined contexts. Temporarily remove `paths:` and confirm the workflow triggers, then re-add the correct path.
</details>

<details>
<summary>Hint 2: the GitLab pipeline runs but the test job is missing on merge requests</summary>

The test job has a `rules: - if:` condition that only matches branch pipelines, not merge request pipelines. Check the predefined variable used: `$CI_COMMIT_BRANCH` is defined for branch pipelines but not for merge request pipelines (use `$CI_MERGE_REQUEST_SOURCE_BRANCH_NAME` for MR pipelines, or use `$CI_PIPELINE_SOURCE == "merge_request_event"` as the condition). The GitLab CI Lint API (via the pipeline editor or `curl`) can tell you which jobs would run for a given pipeline source.
</details>

<details>
<summary>Hint 3: the Bitbucket pipeline passes without running tests</summary>

A step whose script swallows the exit code will always exit 0. Look for `pytest ... || true`, `pytest ...; exit 0`, or a missing `set -e`. Also check that the script actually calls `pytest` and not an empty placeholder. Add `set -euo pipefail` at the top of the script and remove any `|| true` on the pytest line. The build-minutes counter not increasing is correct if you are on a self-hosted runner — that is not related to this fault.
</details>

<details>
<summary>Hint 4: running actionlint and the GitLab lint API locally</summary>

Install actionlint: `brew install actionlint` (macOS) or download from the GitHub releases page. Run from the repository root: `actionlint`. For GitLab: use the pipeline editor's "Validate" button, or `curl -X POST --header "PRIVATE-TOKEN: $GITLAB_TOKEN" --header "Content-Type: application/json" --data "{\"content\":\"$(cat .gitlab-ci.yml | python3 -c 'import sys,json; print(json.dumps(sys.stdin.read()))')\"}" "https://gitlab.com/api/v4/projects/$PROJECT_ID/ci/lint"`.
</details>
