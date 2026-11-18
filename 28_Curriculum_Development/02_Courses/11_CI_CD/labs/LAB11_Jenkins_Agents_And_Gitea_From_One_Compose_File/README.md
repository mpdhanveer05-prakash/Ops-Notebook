# C11-LAB11: Jenkins, agents and Gitea from one Compose file

**Tier:** local-containers. **Cost:** free. **Time:** 90 to 120 minutes. **Automation:** partial (see `lab.yaml`).

## Objective

Bring up a Jenkins LTS controller on Java 21 that is configured only by a plugins list and a JCasC file, two inbound (WebSocket) agents with Node.js and .NET toolchains, and a Gitea server holding the Brewbase `orders-api` repository with a webhook to Jenkins. Success: destroying and recreating the controller container restores identical configuration, the controller has zero executors, and a push to Gitea runs a test job on an agent.

## Environment and cost

- Ubuntu Server 24.04 (VM, WSL2 or native) with Docker Engine and the Compose v2 plugin; `curl`, `git`, `base64`.
- About 3 GB of free RAM and 6 GB of disk (three images are built; Jenkins plugin download needs internet).
- Pinned image tags, checked on 2026-11-17: `jenkins/jenkins:2.580.2-lts-jdk21`, `jenkins/inbound-agent:3395.v6e5377b_0fb_3c-5-jdk21`, `gitea/gitea:1.27.3`. Newer tags will exist when you read this: check Docker Hub and update the tags deliberately, one at a time.
- No accounts, no secrets: `setup.sh` generates two lab-only passwords into `~/c11-lab11/.env`.

## Prerequisites

C11-L11 (the lesson), C12-L13 (Compose v2), C11-L07 (reading a failed build).

## What you will build

```text
host
 |- :3000 -> gitea  (repository brewadmin/orders-api, push webhook)
 |- :8080 -> jenkins (JCasC, 0 executors, job orders-api-test)
 |             ^  WebSocket (outbound from the agents)
 |- agent-node   (label node,   Node.js)
 |- agent-dotnet (label dotnet, .NET 10 SDK)
```

## Steps

All commands are for Ubuntu 24.04. `LAB_DIR` defaults to `~/c11-lab11`.

1. **Prepare the starting state.**
   ```bash
   cd labs/LAB11_Jenkins_Agents_And_Gitea_From_One_Compose_File
   bash setup.sh
   ```
   Expected tail: `Gitea is up at http://localhost:3000 ...`. This copies the Compose file, the Dockerfiles and a *starter* `casc/jenkins.yaml`, generates passwords, starts Gitea, creates user `brewadmin` and pushes the `orders-api` stand-in (with a `Jenkinsfile`) to it.
2. **Read the Compose file and the Dockerfiles** in `~/c11-lab11`. Answer: which file lists the plugins? Where is the Java version decided? Why is the JCasC folder mounted read-only?
3. **Complete `~/c11-lab11/casc/jenkins.yaml`.** It has four TODOs: zero executors, a local security realm with the `admin` user (password from `${JENKINS_ADMIN_PASSWORD}`), no anonymous access, and two permanent inbound agents `agent-node` (label `node`) and `agent-dotnet` (label `dotnet`) with `webSocket: true`. Also add the credential `gitea-brewadmin` (username `brewadmin`, password `${GITEA_PASSWORD}`) and the `orders-api-test` pipeline job from the lesson (section 7.4).
4. **Start the controller.**
   ```bash
   cd ~/c11-lab11 && set -a && . ./.env && set +a
   docker compose up -d --build jenkins
   docker compose logs -f jenkins     # wait for "Jenkins is fully up and running", then Ctrl+C
   ```
   Log in at http://localhost:8080 as `admin` (password in `.env`). Open Manage Jenkins, then System: the system message and the executor count come from your file.
5. **Register the agents.** Fetch each agent's secret and start the agent containers:
   ```bash
   S=$(curl -fsS -u "admin:$JENKINS_ADMIN_PASSWORD" http://localhost:8080/computer/agent-node/jenkins-agent.jnlp | sed -n 's/.*<application-desc[^>]*><argument>\([0-9a-f]\{32,\}\)<.*/\1/p')
   echo "AGENT_NODE_SECRET=$S" >> .env
   ```
   Repeat for `agent-dotnet` (`AGENT_DOTNET_SECRET`), then `set -a; . ./.env; set +a; docker compose --profile agents up -d --build agent-node agent-dotnet`. Both nodes show as connected under Manage Jenkins, then Nodes.
6. **Add the webhook** in Gitea (repository orders-api, Settings, Webhooks, Gitea): target URL `http://jenkins:8080/job/orders-api-test/build?token=brewbase-lab`, content type `application/json`, push events, and an `Authorization` header `Basic <base64 of admin:password>` (`solution.sh` shows the API call that does this). Use "Test delivery" and read the response.
7. **Prove the loop.** Edit a file in `orders-api-work`, commit and push; the job runs within seconds on `agent-node`. In the console log find `running on agent-node`.
8. **Prove it is code.** Recreate the controller:
   ```bash
   docker compose rm -sf jenkins && docker compose up -d jenkins
   ```
   The system message, the executors, the agents and the job return without any click. Then answer in your notes: what survived because of the volume, and what because of `jenkins.yaml`?

`bash solution.sh` performs steps 3 to 6 from the reference files.

## Validation

```bash
bash check.sh
```

Checks: anonymous access is refused; zero executors on the controller; `agent-node` and `agent-dotnet` online; job `orders-api-test` exists; a new push triggers a successful build that ran on `agent-node`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Plugin download fails during `docker compose build` | No internet, or a plugin needs a newer core than the pinned tag | Read the error; the build names the plugin; align the tag or the plugin version |
| Controller log: `Unable to find configuration` or YAML error | JCasC path or syntax | `docker compose exec jenkins ls /var/jenkins_conf/casc`; the log names the line |
| Agent container exits with `403` or `Invalid secret` | Secret from an old controller, or empty `.env` entry | Re-fetch the secret (step 5), then `docker compose --profile agents up -d --force-recreate` |
| Agent says `Connection refused` | The controller URL used by the agent is wrong | The agents use `http://jenkins:8080`; the Jenkins URL in `jenkins.yaml` must be reachable from the agents |
| Gitea "Test delivery" fails with `deny` or `not allowed` | Gitea blocks private targets | `GITEA__webhook__ALLOWED_HOST_LIST=private` in `compose.yaml` |
| Hook returns 403 | Missing or wrong Authorization header | Check the base64 value and that the user may build the job |
| Build waits for "no agent with label node" | Agent offline or label typo | Nodes page; compare `labelString` with the Jenkinsfile |

## Cleanup

```bash
bash cleanup.sh
```

Removes the containers, volumes, locally built images and `~/c11-lab11`.

## Stretch goals

- Run `docker compose down -v` (volume deleted), start again, and explain why the agents' secrets are different and what you must repeat.
- Add the `prometheus` plugin to `plugins.txt` and rebuild; reload JCasC from Manage Jenkins without a restart.
- Replace the inbound agents with one SSH agent and compare the credentials you must manage.
