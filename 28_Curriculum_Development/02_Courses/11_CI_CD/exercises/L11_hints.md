# C11-L11 Jenkins architecture and a controller configured as code: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: where to start</summary>

Run `bash setup.sh`, then read `~/c11-lab11/compose.yaml` and the two Dockerfiles before touching YAML. Answer in your notes: which file decides the Java version, and which decides the plugins? Start the controller with the starter `jenkins.yaml` first: seeing it start insecure (executors, no login) makes the four TODOs concrete.
</details>

<details>
<summary>Hint 2: the JCasC structure</summary>

Everything about the controller sits under `jenkins:`; credentials under `credentials: system: domainCredentials:`; a job under `jobs:` with a Job DSL `script`. The attribute names mirror the UI. If unsure of a name, open Manage Jenkins, Configuration as Code, then "Documentation" (a generated reference of every key your plugin set supports).
</details>

<details>
<summary>Hint 3: the agents</summary>

Each permanent agent needs `name`, `remoteFS`, `labelString` and `launcher: inbound: webSocket: true`. The node's name must equal `JENKINS_AGENT_NAME` in Compose. The secret is not in the YAML: read it from `/computer/<name>/jenkins-agent.jnlp` once the controller runs, and place it in `.env` as `AGENT_NODE_SECRET`.
</details>

<details>
<summary>Hint 4: the webhook</summary>

Test the Jenkins side first with `curl -X POST -u admin:... 'http://localhost:8080/job/orders-api-test/build?token=brewbase-lab'`. When that starts a build, add the same URL and an Authorization header to Gitea and use "Test delivery". If Gitea refuses to deliver, look for the allowed-hosts setting.
</details>

<details>
<summary>Hint 5: the recreate experiment</summary>

`docker compose rm -sf jenkins` removes the container but not the named volume; `docker compose up -d jenkins` creates a new one. Compare `api/json?tree=numExecutors,jobs[name]` before and after. Do the destructive version (`down -v`) only after you have written your answer to "what is lost".
</details>

<details>
<summary>Hint 6: the plugin lock</summary>

Query `/pluginManager/api/json?depth=1&tree=plugins[shortName,version]` and print `shortName:version` lines. Use `jenkins-plugin-cli --plugin-file` with the lock file in the Dockerfile. If the build fails on a core-version message, the message names the plugin.
</details>
