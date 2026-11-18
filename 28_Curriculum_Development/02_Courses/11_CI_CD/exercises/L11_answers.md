# C11-L11 Jenkins architecture and a controller configured as code: knowledge check answers

1. **b.** An executor is a slot on a node that runs one build at a time. (a) plugins are separate; (c) a controller can and should have zero executors; (d) webhooks queue builds, they do not create executors.

2. **b.** Current LTS lines need Java 21 or 25 (Java 17 support ended with LTS 2.541.3), so a `jdk17` image cannot run a current controller. The floating `lts-...` tag also changes under you, so the same file builds different servers over time. (c) is wrong because the controller itself must run on a supported Java.

3. Security (build code can read `JENKINS_HOME`, including the credentials store and keys, when it runs as the Jenkins user on the controller), stability (a runaway build exhausts CPU, memory or disk of the CI system itself), tooling bloat (toolchains belong on agents) and scaling (capacity is added with agents). Most serious: security, because it turns "anyone who can edit a Jenkinsfile" into "anyone who can read every credential".

4. JCasC re-applies the YAML at every start, so the value in Git replaced the UI edit. The admin should change `systemMessage` in `jenkins.yaml` through a pull request (and treat managed settings as read-only in the UI). Credit also noting that the UI edit was never in version control.

5. Inbound WebSocket: the agent makes an outbound HTTP(S) connection to the controller and presents a per-node secret; no inbound port on the agent; works through NAT. SSH: the controller connects to the agent's SSH port using a private key it stores; the agent must be reachable. For containers on a laptop inbound WebSocket is better: no SSH server in the image, no key distribution, only the web port is needed.

6. Gitea blocks webhooks to private or local addresses by default; set `webhook.ALLOWED_HOST_LIST` (environment `GITEA__webhook__ALLOWED_HOST_LIST=private`, or an explicit host list). The next failure is a 403 from Jenkins, because anonymous requests are refused: the webhook must send credentials (an Authorization header for a user with permission to build the job, ideally an API token for a low-privilege user).

7. ```yaml
   jenkins:
     numExecutors: 0
     securityRealm:
       local:
         allowsSignup: false
         users:
           - id: admin
             password: ${JENKINS_ADMIN_PASSWORD}
     authorizationStrategy:
       loggedInUsersCanDoAnything:
         allowAnonymousRead: false
   ```

8. `git:<version>`, a line of the form `id:version` with a real version number. A trustworthy number comes from the version your tested controller actually runs: read it from the plugin manager API (`/pluginManager/api/json?depth=1&tree=plugins[shortName,version]`) or the Plugins page after a successful build, or from the plugin's page on the Jenkins plugin site, and commit the recorded list after testing. Credit answers that do not invent a "latest" number.

9. Back up: `jobs/` (definitions and build history), `credentials.xml` with `secrets/` (useless without each other, protect strictly), `users/` (accounts and API tokens) and `config.xml` and other global XML (regenerable but cheap to keep). Do not back up: `plugins/` (rebuilt from the list), `workspace/` (rebuilt by a checkout), caches and logs. JCasC restores configuration, not data: history, tokens and encrypted secrets are data.

10. The agent's Java is older than the version the class files it receives were compiled for (for example Java 17 against a Java 21 controller). Fix: run the agent on a supported Java by using a `-jdk21` agent image, and rebuild it.
