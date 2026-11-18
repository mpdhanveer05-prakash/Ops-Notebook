# C11-L20 Automated releases and a feature flag for orders-api: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: release-please does not open a release PR after merging Conventional Commits</summary>

Check that the commit messages follow Conventional Commits exactly: `feat: ...`, `fix: ...` with a colon and a space, lowercase type, and no period at the end of the subject line. Also check the `release-please-manifest.json` exists and lists the package path. The `release-please` GitHub Action must run on `push: branches: [main]` and have `contents: write` and `pull-requests: write` permissions. Look at the Action's output log for parse errors.
</details>

<details>
<summary>Hint 2: the GitHub Release is created but the image digest is not attached</summary>

After `release-please` creates the release, add a workflow step that runs on `release: published` and uploads the image digest as a release asset. Use `gh release upload ${{ github.event.release.tag_name }} digest.txt` where `digest.txt` was saved during the build job. The `release` event does not automatically have access to the build job's outputs — either re-build on release or save the digest to a file in the repository or as an artifact.
</details>

<details>
<summary>Hint 3: the OpenFeature flag endpoint returns a fixed value regardless of flagd</summary>

Check that the application's OpenFeature provider is configured to point at the running `flagd` instance (`http://localhost:8013`). If you are using the `flagd` provider for the Node.js or Go SDK, the host and port must match where `flagd` is listening. Also check that the flag key in the application code matches the key defined in the `flagd` configuration file.
</details>

<details>
<summary>Hint 4: enabling the flag in production without redeploying</summary>

`flagd` reads its configuration from a file (or a remote source). To enable a flag without redeploying, update the `flagd` configuration file on the host (or push an update to the remote URL) and either restart `flagd` or use its file-watch feature (enabled by default for local files). The application does not need to restart — OpenFeature evaluates the flag on each call to the SDK.
</details>
