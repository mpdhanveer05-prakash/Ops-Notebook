# C11-L12 Declarative pipelines and multibranch projects: knowledge check answers

1. **b.** The Groovy (stages, `when`, `post`, the orchestration) runs on the controller; only the `sh` and similar steps execute on the agent. This is why heavy logic belongs in shell scripts and why the Jenkinsfile Groovy must stay small.

2. **c.** `cleanup` runs after all other post conditions, whatever the result, which makes it the right place for `cleanWs()`. `always` runs every time but before `cleanup`.

3. In `sh "echo ${TOKEN}"` Groovy interpolates the value **before** the shell runs, so the secret is placed into the Groovy process and into the command line (visible in process lists and logs; Jenkins warns about it). In `sh 'echo $TOKEN'` the string is not interpolated: the shell reads the environment variable bound by `withCredentials`, and Jenkins can mask exact occurrences in the output. Hence single quotes.

4. Masking replaces the exact secret string; the Base64 encoding is a different string, so it is not recognised. Response: (1) treat the token as compromised and revoke or rotate it; (2) delete the build or its log so the value is no longer readable (and check whether the log was forwarded elsewhere); (3) remove the line from the Jenkinsfile; (4) prevent recurrence (single quotes, no `env` or `set -x`, a secret scanner in the pipeline, review of credential blocks). Credit also for checking who could read the log.

5. Possible causes: the test command found no tests (wrong project path or filter); the logger wrote the XML to a different path than `junit` reads; the shell command swallowed the exit code (`|| true`) or the tests ran but results were not published; the wrong job configuration compiled an empty test project. Make it fail with `junit allowEmptyResults: false` (so no results fails the build), check the test count in the log and fail when it is zero, and never use `|| true`.

6. ```groovy
   stage('Verify') {
     failFast true
     parallel {
       stage('Lint') { steps { sh 'node --check server.js' } }
       stage('Unit') { steps { sh 'npm test' } }
     }
   }
   ```

7. It scans the owner's repositories, creates a multibranch project per repository with a Jenkinsfile, and inside it a job per branch and per pull request (removing jobs for deleted branches); it can register the webhooks. Jenkins sends a **commit status** (success, failure, pending) for each build to Gitea, shown as a check on the commit and the pull request.

8. For pull requests from untrusted sources, the Gitea (like the GitHub) branch source builds with the Jenkinsfile from the **target** branch rather than the fork's, based on the trust level setting, so the malicious edit is not run. Also: do not expose credentials to PR builds (credentials scoped to the folder of protected branches; deploy stages guarded by `when { branch 'main' }`), run PR builds on agents with no secrets and no network route to production, and require review before building PRs from unknown authors.

9. ```groovy
   stage('Pull request only') {
     when { changeRequest() }
     steps { echo "PR ${env.CHANGE_ID} targets ${env.CHANGE_TARGET}" }
   }
   ```

10. Check which pipeline or library calls it, whether the method is genuinely needed, and what the signature permits (a file-system delete on the controller, in a controller process that holds credentials). Safer alternative: do the file work in a shell step on the agent (`sh 'rm -rf dist'`) or use the built-in step `deleteDir()`, or put the logic in a reviewed shared library. Approve only the exact signature, never broad ones.

11. It is no longer developed (maintenance only), so new features and fixes go to the standard pipeline views, and writing pipelines in a visual editor produces files that are harder to review than a Jenkinsfile written and linted as text.
