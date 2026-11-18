# C11-L15 Azure DevOps and Azure Pipelines fundamentals: knowledge check answers

1. **b.** Concurrency is set by the parallel jobs available to the organisation. More agents do not add concurrency (a) and it is not per project (c); a run waiting for approval does not consume a parallel job (d).

2. **b.** `${{ }}` template expressions are evaluated when the YAML is expanded, before the run. `$(...)` macros are replaced just before a task runs, `$[ ]` is a runtime expression, `$AGENT_NAME` is a shell variable read by the script.

3. A task is a packaged, versioned unit with typed inputs (for example `PublishTestResults@2`, `UseDotNet@2`) that integrates with the service (test tabs, service connections, caching UI). A script step runs shell you write. Prefer a task when you need that integration or a service connection; prefer a script for logic you want to run identically on a laptop and for transparency.

4. (1) Use a self-hosted pool (`pool: name: ...`): free (one parallel job, no time limit) and reaches private networks, but you maintain and secure the agent. (2) Link an Azure subscription for billing so the Microsoft-hosted free grant applies (1 job, 60 minutes per job, 1,800 minutes per month on the day this was checked): clean disposable VMs with preinstalled tools, but limits and a billing relationship. Paid hosted parallel jobs remove the limits at a cost.

5. (a) The capability name does not match exactly (case or spelling): compare with the agent's Capabilities tab. (b) Capabilities are read when the agent starts: Docker was installed after start, so restart the agent. (c) The tool is not found by the agent user's PATH, or Docker is installed in the *host* but not in the agent container (the container does not see it). Also: the job targets a different pool than the one holding the agent, or the agent is offline.

6. ```yaml
   variables:
     - group: brewbase-lab
     - name: buildConfiguration
       value: Release
   ```
   When a variable group is used, `variables` must be a list (the mapping form cannot hold a `group` entry), so inline variables use `name`/`value` items.

7. The trigger is evaluated and a run is queued; the YAML is expanded (parameters and templates resolved, errors found); each job is queued to its pool; the scheduler checks available parallel jobs and finds an online agent whose capabilities satisfy the demands; the agent receives the job over its outbound connection, checks out the repository and runs the steps.

8. Secret variables are not exposed to scripts as environment variables automatically. Map explicitly: `- bash: ./deploy.sh` with `env: { DEPLOY_TOKEN: $(DEPLOY_TOKEN) }`. Then the script can read `$DEPLOY_TOKEN` and the log masks it.

9. `./config.sh --unattended --url https://dev.azure.com/<org> --auth pat --token <PAT> --pool <pool> --agent <name> --replace --acceptTeeEula`; the PAT needs the **Agent Pools (Read & manage)** scope. (The container's `start.sh` does this and removes the registration on shutdown.)

10. The agent polls Azure DevOps over HTTPS, so the network needs only outbound access to the service (documented URLs such as `dev.azure.com` and the agent download host), not inbound rules; it works behind NAT. Jenkins inbound (WebSocket) agents behave the same way; Jenkins SSH agents are the opposite (controller connects in).

11. In a plain YAML scalar a colon followed by a space starts a mapping, so `echo "status: ok"` is read as a nested key. Quote the whole value: `- script: 'echo "status: ok"'`, or use a block scalar (`- script: |` then the command on the next line), or avoid the colon.
