# C11-L17 Promote inventory-api through three environments: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the VM resource does not appear in the environment after running the registration script</summary>

The registration script must be run on the VM, not on your laptop. SSH to the target VM and run the script copied from the Azure DevOps environment resource page. The script installs the agent binary and registers it. Check the agent's status on the VM: `systemctl status vstsagent.*`. If it failed to start, check the output of `journalctl -u vstsagent.*` for connection or authentication errors.
</details>

<details>
<summary>Hint 2: a feature branch can still reach the staging environment despite the branch control check</summary>

The branch control check's pattern must be exact. `refs/heads/main` does not match `main`. Check the check's configuration: in the environment's settings under "Approvals and checks", open the "Branch control" check and verify the allowed branches field contains `refs/heads/main` (not `main` alone). Alternatively, use `main` and tick "Verify branch protection".
</details>

<details>
<summary>Hint 3: the deployment job fails with "No resources found in environment"</summary>

The environment must have at least one registered VM resource before a deployment job can target it. Register the VM (see Hint 1) and confirm it shows up in the environment's Resources tab. The agent must be "Online" (green dot). If it shows "Offline", restart the agent service on the VM.
</details>

<details>
<summary>Hint 4: the pipeline artifact is not available in the deployment stages</summary>

The artifact must be published in the build stage with `- publish: $(Build.ArtifactStagingDirectory)/digest.txt` (or `task: PublishBuildArtifacts`) and downloaded in each deployment stage with `- download: current` (downloads all artifacts from the current run). Alternatively, use `artifact: drop` to target a specific artifact by name. Pipeline artifacts are scoped to the run; they are not the same as workspace files.
</details>
