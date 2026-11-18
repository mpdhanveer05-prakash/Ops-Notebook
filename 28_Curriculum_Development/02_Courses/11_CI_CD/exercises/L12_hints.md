# C11-L12 Declarative pipelines and multibranch projects: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: start small</summary>

Write the Jenkinsfile with one stage that runs `echo "on $NODE_NAME"`. Lint it with the validator endpoint, push it, and watch the multibranch scan pick it up. Then add stages one at a time. A pipeline that has never run is the hardest to debug.
</details>

<details>
<summary>Hint 2: parallel and failFast</summary>

`failFast true` goes inside the stage that contains `parallel`, not inside a nested stage. Both parallel stages share the workspace unless you give them separate agents, so keep them read-only on the same files (lint reads, tests write only `junit.xml`).
</details>

<details>
<summary>Hint 3: test results that must exist</summary>

Use `junit allowEmptyResults: false, testResults: '...'` inside `post { always { ... } }` of the test stage. For .NET the logger is a NuGet package referenced by the test project (`JunitXml.TestLogger`); for Node.js use the junit reporter and give it a destination file. Check the file exists on the agent by adding `sh 'ls -l junit.xml'` while debugging.
</details>

<details>
<summary>Hint 4: the credential</summary>

Define nothing in the Jenkinsfile except the ID `deploy-token`. Use `string(credentialsId: 'deploy-token', variable: 'DEPLOY_TOKEN')` and single quotes around the shell. After the build, download the console text and search it with `grep -F "$DEPLOY_TOKEN"` (the value is in `~/c11-lab11/.env`); the search must find nothing.
</details>

<details>
<summary>Hint 5: the pull request and the status</summary>

The PR job is named `PR-<number>` inside the multibranch project. Break a test on the feature branch, push, and wait for the PR job: Gitea shows the failed status on the pull request. If no status appears, check that the Jenkins user in Gitea has write permission on the repository.
</details>

<details>
<summary>Hint 6: PIPELINE.md</summary>

Good candidates for a shared library: the credential check, the publish steps, anything copied between the two Jenkinsfiles. For the malicious pull request, name the trust setting for untrusted authors and the scope of the credential.
</details>
