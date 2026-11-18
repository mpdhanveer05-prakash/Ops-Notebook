# C11-L11 Jenkins architecture and a controller configured as code: reference solution and marking notes

`labs/LAB11_Jenkins_Agents_And_Gitea_From_One_Compose_File/solution.sh` installs `files/solution/jenkins.yaml`, builds and starts the controller, reads both agent secrets, starts the agents and registers the Gitea webhook. The YAML files parse and the scripts pass `bash -n`; they were not run against Docker on the authoring machine.

## Reference configuration (essentials)

```yaml
jenkins:
  numExecutors: 0
  mode: EXCLUSIVE
  securityRealm:
    local:
      allowsSignup: false
      users: [{ id: admin, password: "${JENKINS_ADMIN_PASSWORD}" }]
  authorizationStrategy:
    loggedInUsersCanDoAnything: { allowAnonymousRead: false }
  nodes:
    - permanent: { name: agent-node, remoteFS: /home/jenkins/agent, labelString: node, numExecutors: 2, launcher: { inbound: { webSocket: true } } }
    - permanent: { name: agent-dotnet, remoteFS: /home/jenkins/agent, labelString: dotnet, numExecutors: 2, launcher: { inbound: { webSocket: true } } }
```

The full file also sets the Jenkins URL, the `gitea-brewadmin` credentials reference and the `orders-api-test` job.

## Marking notes

| Requirement | Evidence expected | Common shortfall |
|---|---|---|
| 1. Hardened YAML, no secrets | An anonymous `curl` returns 401 or 403; `grep -nE 'password: [^$]' jenkins.yaml` finds nothing | Password typed into the YAML; `allowAnonymousRead` left true |
| 2. Pinned image and lock file | `FROM jenkins/jenkins:<full version>-lts-jdk21`; `plugins.lock.txt` lines `id:version` used by the Dockerfile | `latest` or `lts` tags; a lock file nobody uses |
| 3. Ports and mount | `127.0.0.1:` prefixes; `:ro` on the casc mount | Ports published on all interfaces |
| 4. Webhook build on an agent | Console line `running on agent-node` | Build ran on the controller (executors not zero) |
| 5. Recreate | Same `numExecutors` and job list before and after; learner can say the volume provided history | Deleting the volume and then claiming "identical" |
| 6. NOTES.md | Backs up jobs and history, credentials with secrets, users; excludes plugins, workspace, caches; one defensible reason per plugin | "Back up everything" or no reasoning |
| 7. check.sh | All PASS | - |

Full marks need an explanation (not only output) of why each setting is there. Deduct for any committed secret, any floating tag, and any claim that the lab was run if it was not.
