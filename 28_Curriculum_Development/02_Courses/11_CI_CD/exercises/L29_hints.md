# C11-L29 The broken-pipeline bank: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: GitHub Actions — "Error: This request has been blocked because it is using Node.js 16 actions"</summary>

The workflow uses an action whose `action.yml` specifies `using: node16`. Find which action it is from the error message (it names the action and version). Check the action's GitHub releases page for a version that updated the runtime to `node20` or `node24`. Update the `uses:` line in the workflow. Example: `uses: actions/upload-artifact@v3` → `uses: actions/upload-artifact@v4`. Run `actionlint` after the fix to catch any other Node 16 actions.
</details>

<details>
<summary>Hint 2: GitLab — job succeeds but the deployment variable is empty</summary>

The variable is marked as protected in the GitLab CI/CD settings. Protected variables are only available on protected branches. The failing job is on a feature branch (not protected). Either: (a) add a guard at the top of the job script (`[ -z "$DEPLOY_URL" ] && { echo "ERROR: DEPLOY_URL is empty"; exit 1; }`), which converts the silent failure into a readable error, or (b) make the branch protected for testing (then revert). The long-term fix: test on a protected branch, or use an unprotected variable for non-production environments.
</details>

<details>
<summary>Hint 3: Jenkins — agents are offline after an image update</summary>

The agent image was updated and the Java version changed. Jenkins requires the agent JVM to match the controller's Java baseline. Check the Jenkins controller's log: `Manage Jenkins > System Log`. Look for a message about Java version incompatibility. On the agent container, run `java -version`. If it shows Java 17 but the controller requires Java 21, update the agent image tag to one that includes Java 21 (the `jdk21` tag for `jenkins/inbound-agent`).
</details>

<details>
<summary>Hint 4: how to write a good incident note under time pressure</summary>

Use this template for each broken pipeline: "Pipeline: [name/platform]. Symptom: [exact error message, job, step]. Scope: [one job / all jobs / one platform]. Evidence: [what log line, what tool output confirmed the cause]. Cause: [one sentence]. Fix: [specific command or config change]. Prevention: [one specific action — subscribe to notices, add a version check, update a checklist]." Write the note as you diagnose, not after. This keeps the evidence fresh and the note accurate.
</details>
