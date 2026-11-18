# C11-L02 GitHub Actions fundamentals: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the run does not start at all</summary>

Look at the Actions tab: a YAML error shows as a banner on the workflow, a filter mismatch shows nothing. Run `actionlint` on the file. Check that the file is at `.github/workflows/<name>.yml` on the branch you pushed, and that `on:` lists `pull_request` without a `branches` filter that excludes your target branch.
</details>

<details>
<summary>Hint 2: cancelling older runs with concurrency</summary>

Add at workflow level:

```yaml
concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true
```

The group is the identity of "the same thing"; a new run in the same group cancels the one in progress. Test by pushing two commits to a branch within a few seconds and look for a "cancelled" run.
</details>

<details>
<summary>Hint 3: the step summary</summary>

`$GITHUB_STEP_SUMMARY` is a file path. Append Markdown to it: `echo "Build version **$BUILD_VERSION**" >> "$GITHUB_STEP_SUMMARY"`. The text appears on the run's summary page, not in the log. Put the version in an `env:` variable first.
</details>

<details>
<summary>Hint 4: running actionlint in CI</summary>

Either download the release (`bash <(curl -s https://raw.githubusercontent.com/rhysd/actionlint/main/scripts/download-actionlint.bash) 1.7.12` then `./actionlint -color`) or use the container image: `docker run --rm -v "$PWD:/repo" --workdir /repo rhysd/actionlint:1.7.12 -color`. The job needs `actions/checkout` first, otherwise there is nothing to lint.
</details>

<details>
<summary>Hint 5: breaking the workflow on purpose</summary>

On a branch change `needs: [lint-workflows, version]` to `needs: [lint-workflows, versoin]`. actionlint reports an undefined job in `needs`; if you push it, GitHub refuses to start the run and shows an error on the workflow file instead. Record which of the two you saw in `RUNS.md`, and fix it on the branch.
</details>
