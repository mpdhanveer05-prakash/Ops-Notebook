---
id: C11-L11
course: C11
module: C11-M4
title: Jenkins architecture and a controller configured as code
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C11-L07, C12-L13]
environment: local-containers
cost: "Free. Docker Engine with Compose v2; about 3 GB of RAM for Jenkins, two agents and Gitea; no accounts."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine with the Compose v2 plugin", "Jenkins LTS (jdk21 image)", "Jenkins Configuration as Code plugin", "Gitea", "curl and git"]
diagrams: [C11-D06]
labs: [C11-LAB11]
deprecations: [DEP-39]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Jenkins architecture and a controller configured as code

## 1. Lesson introduction

Brewbase's platform team inherits a Jenkins server. Nobody knows how it was set up. Builds run on the server itself, so one bad `npm install` once filled its disk and took every pipeline down. The list of installed plugins lives only in a web page, two admins have the same password, and when the virtual machine was rebuilt last year "a few settings" were lost and noticed weeks later. The team wants to keep Jenkins (many employers run it, and the lessons of this module transfer to any self-hosted CI) but to run it the way they run everything else: from files in Git that rebuild the same server on demand.

That is what this lesson does. You will learn how Jenkins is built from a **controller**, **agents**, **executors** and **plugins**; why builds must not run on the controller; what lives in `JENKINS_HOME`; how to install a pinned set of plugins; how to describe security, agents and credentials references in a single YAML file with the **Configuration as Code** (JCasC) plugin; how agents run in containers and connect; and how a local **Gitea** server sends a webhook to Jenkins. You finish with a hardened controller you can destroy and recreate.

**The problem this lesson solves:** a CI server configured by clicking is a pet. After this lesson you can run Jenkins as cattle: pinned image, pinned plugins, configuration in Git, builds on disposable agents.

## 2. Prerequisites

- C11-L07: diagnosing broken builds (you will read controller and agent logs).
- [C12-L13](../../12_Docker/lessons/L13_Compose_V2_Fundamentals_The_Brewbase_Stack_In_One_File.md): Compose v2 services, networks, volumes and health checks. You will write and run a multi-service Compose file.
- Linux basics: environment variables, file permissions, `curl`.
- Git basics from C09: commit, push, remote.

**Self-check:**

1. What does a named Docker volume keep that the container's writable layer does not? (Data that survives `docker rm`, because it is stored outside the container's lifecycle.)
2. In Compose, how does one service reach another? (By service name over the project network.)
3. Why is "build on the CI server itself" risky? (Untrusted or buggy build code shares the host, disk and credentials with the CI system.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the controller, agent, executor and plugin architecture and why builds should not run on the controller.
2. Run a Jenkins LTS controller on Java 21 with persistent storage and one or more agents in containers.
3. Configure Jenkins entirely as code with Configuration as Code (JCasC) and a pinned plugin list.
4. Connect Jenkins to a local Git server (Gitea) with webhooks, and apply initial hardening (no anonymous access, CSRF protection, agent-to-controller security).

## 4. Conceptual explanation

### 4.1 The four building blocks

**Controller.** The Jenkins process that holds the configuration, the job definitions, the build history, the user database and the web interface. It decides what runs, where and when. (Older documents call it the "master"; current documents say "controller".) It is a Java application. There is exactly one active controller per installation: Jenkins does not cluster the controller, which is why it must be backed up and quick to rebuild.

**Agent.** A machine or container that runs build work. It runs a small Java program (the agent, or "remoting") that connects to the controller and receives work. Agents can be permanent (always registered, like the two in this lab) or created on demand (a container or cloud VM per build).

**Executor.** A slot on a node, able to run one build step sequence at a time. A node with two executors runs two builds in parallel. The controller node also has an executor count, **which you should set to zero**.

**Plugin.** Nearly everything beyond the core is a plugin: Pipeline, Git, Credentials, Gitea, the Configuration as Code plugin itself. Plugins are Java archives loaded into the controller process, which is the first reason to treat them as part of your supply chain.

**Label.** A tag on an agent (`node`, `dotnet`, `linux`) used by a pipeline to say where a stage should run: `agent { label 'dotnet' }`.

**Why not build on the controller?** Four reasons, in order of importance:

1. *Security.* Build steps are arbitrary code written by developers. On the controller they run as the Jenkins user and can read `JENKINS_HOME`, which contains the credentials store, its encryption keys and every job's configuration. A build on an agent can touch only what that agent holds.
2. *Stability.* A build that exhausts memory, CPU or disk on the controller takes the whole CI system down. An agent can be restarted or replaced.
3. *Tooling.* Each agent can carry the toolchain a build needs (Node, .NET SDK, Docker) without bloating the controller image.
4. *Scale.* You add capacity by adding agents, not by enlarging the controller.

The rule is therefore: **zero executors on the controller** (and the node mode set to "exclusive", so only jobs that ask for it by label could ever run there).

### 4.2 Java baseline and image tags (what changed)

Older tutorials install Jenkins on Java 8, 11 or 17. That is no longer possible. Jenkins' Java support policy lists **Java 21** (first LTS 2.479.1, October 2024) and **Java 25** (first LTS 2.541.1, January 2026) as supported; Java 17 stopped being supported after LTS 2.541.3 (March 2026), and older Java versions are unsupported: the controller will not start on them. An agent must also run a Java version the controller supports, because the agent program runs on it. This is DEP-39 in the project's deprecation list.

For containers, the official image `jenkins/jenkins` has tags such as `2.580.2-lts-jdk21`: the Jenkins version, `lts` (the long-term-support line) and the JDK. On 2026-11-17 the newest `jdk21` LTS tag on Docker Hub was `2.580.2-lts-jdk21`, and the matching agent image `jenkins/inbound-agent` had the tag `3395.v6e5377b_0fb_3c-5-jdk21`. Treat those as a snapshot, not a recommendation to stay: you re-check, bump and test on a schedule (lesson C11-L14).

**LTS or weekly?** Jenkins publishes a new *weekly* release about every week and picks an *LTS* (long-term support) baseline roughly every twelve weeks, then issues two or three point releases of that baseline with only fixes. A team that depends on Jenkins for delivery runs LTS. Never use the floating `latest` or `lts` tags in a file you commit: the same file would build a different server next month. Use a full version tag.

### 4.3 JENKINS_HOME: everything that matters

The controller keeps its state in one directory, `JENKINS_HOME` (`/var/jenkins_home` in the container). Its main parts:

| Path | What it holds | Back up? |
|---|---|---|
| `config.xml` | Global settings, security configuration | Yes, but with JCasC it is regenerated |
| `jobs/<name>/config.xml` and `builds/` | Job definitions and build history | Yes (history), jobs-as-code can be rebuilt |
| `credentials.xml`, `secrets/` | Encrypted credentials and the keys that decrypt them | Yes, and protect strictly: the keys and the data together unlock everything |
| `plugins/` | Installed plugin files | No: rebuild from `plugins.txt` |
| `users/` | User records and API tokens | Yes (unless the realm is external) |
| `nodes/` | Permanent agent definitions | Regenerated from JCasC |
| `workspace/` | Build workspaces | No |
| `war/`, `logs/`, `caches/` | Unpacked web app, logs, caches | No |

Two lessons follow. First, if `JENKINS_HOME` lives inside the container's writable layer, `docker rm` deletes the server's memory: mount a **named volume** at `/var/jenkins_home`. Second, "configuration as code" does not remove the need to back up: job history, user tokens and encrypted credentials are *data*, not configuration. Backup and restore are practised in C11-L14.

### 4.4 Plugins: the update centre, dependencies and a pinned list

Jenkins' *update centre* is the catalogue of plugins and versions. Installing a plugin through the web page pulls its dependencies too, which is convenient and exactly the problem: nobody can say afterwards which versions are installed or why. For reproducibility you install plugins from a **list** while building the image, using the **plugin installation manager** that ships in the official image as `jenkins-plugin-cli`:

```text
# plugins.txt
configuration-as-code
job-dsl
workflow-aggregator
git
gitea
credentials-binding
```

```dockerfile
FROM jenkins/jenkins:2.580.2-lts-jdk21
COPY --chown=jenkins:jenkins plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt
```

Three facts to hold:

- The tool resolves the **dependency chain**: a plugin lists the plugins it needs, and those list theirs. You name the ones you want, and the tool downloads the rest. A plugin may also require a *minimum core version*; if you pin an old core, the build fails and names the plugin that needs a newer one.
- A line with only an ID installs the latest compatible version available when the image is *built*. To **pin**, write `id:version`. A realistic workflow is to build once, record exactly what was installed, and commit that record as the pinned list. The lab ships a tiny helper idea for this (section 7.3).
- Each plugin is code running inside the controller. Install fewer plugins, from maintained projects, and remove the ones you stop using. Plugins marked "adopt this plugin" or with security warnings in the update centre are a risk to retire.

### 4.5 Configuration as Code: jenkins.yaml

The **Configuration as Code** plugin (JCasC) reads YAML and sets Jenkins' global configuration from it at start-up. The YAML mirrors the configuration pages: `jenkins:` for core settings (security realm, authorisation, executors, nodes), `unclassified:` for settings that plugins add to the System page, `credentials:` for credentials, `tool:` for tool installations, and `jobs:` to create jobs with Job DSL.

The file contains **no secrets**: it contains references such as `${JENKINS_ADMIN_PASSWORD}`, which JCasC replaces with the value of an environment variable (or a file or a secret store) at load time. You commit `jenkins.yaml`; you inject the values at run time. The location is given by the environment variable `CASC_JENKINS_CONFIG` (a file, a directory of YAML files, or a URL).

A first version:

```yaml
jenkins:
  systemMessage: "Brewbase CI - configured by JCasC, do not edit in the UI"
  numExecutors: 0
  mode: EXCLUSIVE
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

Important behaviours:

- JCasC applies the file **at every start** (and on an explicit reload). Changes made in the UI for the same settings are overwritten at the next restart: that is the point, and why the system message above says so.
- A mistake in the YAML (unknown key, wrong type) makes JCasC log the problem; depending on the version and the setting, Jenkins may still start with part of the configuration missing. Always read the start-up log after a change.
- Not everything is configurable through JCasC. The lab uses the **Job DSL** plugin in the `jobs:` section to create jobs, and later lessons put the real pipelines in `Jenkinsfile`s in Git.

### 4.6 Agents: inbound (WebSocket) versus SSH

Every connection needs an initiator. There are two main ways to attach a permanent agent:

| | Inbound (agent connects to the controller) | SSH (controller connects to the agent) |
|---|---|---|
| Network | Only an outbound connection from the agent. Works from behind NAT and for containers on any network | The controller must reach the agent's SSH port |
| Credentials | An agent secret (from the controller) per node | An SSH key pair; the controller stores the private key |
| Transport | **WebSocket** over the normal HTTP(S) port (preferred), or the older TCP port | SSH |
| Typical use | Containers, laptops, agents in other networks | Static Linux VMs the controller can already reach |

*WebSocket* mode means the agent opens a normal HTTP connection to the Jenkins URL and upgrades it; you need only the web port reachable through any reverse proxy that allows WebSockets. The older *TCP* mode needs an extra fixed port on the controller (the "inbound agent port"), which is one more thing to open and secure; disable it unless you need it.

In the lab each agent is a container from `jenkins/inbound-agent` plus a toolchain (Node.js or the .NET SDK). The container's environment carries `JENKINS_URL`, `JENKINS_AGENT_NAME`, `JENKINS_SECRET` and `JENKINS_WEB_SOCKET=true`. The agent Java version must be one the controller supports: the `-jdk21` tag settles it.

**Docker-based agents** means two different things; keep them apart. (a) *The agent itself runs in a container*, as here. (b) *A pipeline stage runs inside a container* chosen by the Jenkinsfile (`agent { docker { image '...' } }`), which needs the Docker CLI and socket on the agent and is covered in C11-L12.

### 4.7 Initial hardening

A fresh Jenkins is a remote-code-execution service with a login page. Before anything else:

1. **No anonymous access.** Authenticated users only (`allowAnonymousRead: false`). Jenkins has no passwordless default worth keeping.
2. **A real authorisation strategy.** `loggedInUsersCanDoAnything` is the minimum; the matrix-based strategies grant per-permission rights to users and groups and are the next step for a team.
3. **CSRF protection** (the "crumb issuer"). Browsers could be tricked into submitting requests to Jenkins with the user's cookies. A crumb is a per-session token that scripted POST requests must send. It is on by default in current Jenkins; keep it on, and do not "fix" a script by turning it off (use an API token, which does not need a crumb).
4. **Agent-to-controller security.** Agents are less trusted than the controller. In current Jenkins this protection is always on: an agent cannot ask the controller to read arbitrary files or run arbitrary commands. Do not look for a setting to disable it; older guides that tell you to are out of date.
5. **Zero executors on the controller** (section 4.1).
6. **Plain HTTP stays on localhost.** The lab binds the ports to `127.0.0.1`. A shared Jenkins needs TLS (C04, C11-L21).

### 4.8 Gitea and webhooks

CI needs a source to watch. **Gitea** is a lightweight self-hosted Git service (one binary, one container, SQLite for small installs). It gives you pull requests, users and webhooks with no account on a public service and no public exposure, which is why labs use it.

A **webhook** is the push model: when something happens in the repository (a push), the Git server sends an HTTP request to a URL you chose. Jenkins then starts the job. The alternative, *polling*, makes Jenkins ask the repository every few minutes; it works but is slower and wastes load. Two practical points:

- Gitea refuses to deliver webhooks to private addresses unless you allow them, with the setting `webhook.ALLOWED_HOST_LIST` (environment variable `GITEA__webhook__ALLOWED_HOST_LIST`). In the lab it is set to `private`, because Jenkins is a container on a private network. A webhook that "never arrives" is very often this.
- The request must be authorised, because anonymous access is off. The lab sends an `Authorization` header with the Jenkins user's credentials; in lesson C11-L12 you replace this with the Gitea plugin, which registers hooks and reports commit status back.

## 5. Architecture and working principles

### 5.1 The Brewbase CI host

```mermaid
%% C11-D06 Jenkins controller, agents, Gitea and Nexus on one host
%% Used in: C11-L11. Alt text: One Docker host drawn as a box containing a Jenkins controller with zero executors, two inbound agents that connect to it over WebSocket, a Gitea server that sends a push webhook to Jenkins, and an optional Nexus repository that the agents publish to.
flowchart LR
    dev["Developer"] -->|"git push"| gitea
    subgraph host["Docker host (Ubuntu 24.04), ports bound to 127.0.0.1"]
        gitea["Gitea<br/>repository orders-api"]
        subgraph ctl["Jenkins controller (jdk21, 0 executors)"]
            jenkins["Jenkins<br/>plugins from plugins.txt"]
        end
        casc[("casc/jenkins.yaml<br/>read-only mount")]
        home[("jenkins_home<br/>named volume")]
        agentn["agent-node<br/>label node, Node.js"]
        agentd["agent-dotnet<br/>label dotnet, .NET SDK"]
        nexus["Nexus CE (optional, C11-L06)"]
    end
    gitea -->|"push webhook (authorised POST)"| jenkins
    casc -->|"loaded at every start"| jenkins
    jenkins --- home
    agentn -->|"WebSocket, outbound from agent"| jenkins
    agentd -->|"WebSocket, outbound from agent"| jenkins
    jenkins -.->|"assigns builds by label"| agentn
    jenkins -.->|"assigns builds by label"| agentd
    agentn -->|"git clone"| gitea
    agentn -.->|"publish artifacts"| nexus
```

*Figure C11-D06. The lab host: Gitea, a Jenkins controller that runs no builds, two inbound agents, and an optional Nexus.*

How to read it:

1. A developer pushes to the `orders-api` repository in Gitea.
2. Gitea sends an authorised HTTP request (the webhook) to the Jenkins job's trigger URL.
3. The controller, which has loaded `casc/jenkins.yaml` at start-up and keeps its state in the `jenkins_home` volume, queues a build and looks for an executor with the label the pipeline asks for.
4. The agent with that label (`agent-node`) already holds an outbound WebSocket connection to the controller; the controller sends it the work.
5. The agent clones the repository from Gitea, runs the steps and streams the log back. If the pipeline publishes, the agent talks to Nexus (C11-L06, used from C11-L13).

*Alt text: A Docker host contains Gitea, a Jenkins controller with zero executors, two inbound agents labelled node and dotnet connecting over WebSocket, and an optional Nexus; the controller reads its configuration from a mounted YAML file and stores its state in a named volume.*

### 5.2 What happens when the controller starts

1. The container starts the JVM (Java 21) with the Jenkins web application.
2. Jenkins loads `JENKINS_HOME` from the volume (or creates it on first start) and loads the plugins from `plugins/`, ordered by dependencies. A plugin that cannot load is reported as failed in the log and in the Manage Jenkins page.
3. The Configuration as Code plugin finds the YAML through `CASC_JENKINS_CONFIG`, substitutes `${...}` from the environment, and applies each section. Jobs listed under `jobs:` are created through Job DSL.
4. The web interface opens. With the setup wizard disabled (`-Djenkins.install.runSetupWizard=false`) no admin password is printed: the user from the security realm exists because JCasC created it.
5. Permanent agents defined in JCasC exist as *nodes* in a disconnected state until their processes connect.

The consequence for operations: **the container is disposable, the volume is not**. You can delete and recreate the container at any time and the YAML re-applies; deleting the volume loses history, tokens and the controller's keys (and therefore every agent secret changes).

### 5.3 How an inbound agent joins

1. The agent process starts with `JENKINS_URL`, its node name and the node's secret.
2. It opens a WebSocket to `http://<controller>/wsagents/` (WebSocket mode) and presents the secret. The secret is derived from the node name and a controller key, so the controller can verify it without storing a password per node.
3. The controller marks the node online and sends build requests whose label matches.
4. The agent creates a **workspace** under its remote root (`/home/jenkins/agent`) for each job, clones, builds and keeps the files until a cleanup removes them (C11-L14).
5. If the connection drops, the agent reconnects; builds running at the time fail unless the pipeline survives restarts.

### 5.4 Trust boundaries

Draw three zones. The **controller** is the most trusted: it owns credentials and can start anything. **Agents** run code from repositories, so they are semi-trusted: a compromised agent should expose only what that agent was given, and agent-to-controller security stops it asking the controller for more. **Repositories** hold code written by many people: a developer who can change a Jenkinsfile can run anything on any agent that job can use. Each practice in this lesson (zero executors, per-toolchain agents, secrets as references, no anonymous access) narrows one of those paths.

## 6. Real-world engineering examples

**Rebuilding after a disk failure.** A team's Jenkins VM loses its disk. Because the image tag, `plugins.txt` and `jenkins.yaml` are in Git and the `jenkins_home` backup is nightly, they start a new VM, run `docker compose up -d`, restore the volume and have the server back in under an hour. The old server, configured by hand over six years, could not have been rebuilt at all.

**The plugin that broke Tuesday.** An admin clicks "update all" and a plugin requiring a newer core takes the controller down. With a pinned `plugins.txt` the update is a pull request that builds a new image, runs the check script and rolls out only if it passes; rollback is the previous image tag.

**Isolation by toolchain.** One agent image has the .NET SDK, another Node.js. A build that needs `dotnet` asks for `label 'dotnet'`. When the .NET SDK is upgraded, you rebuild one agent image and nothing else changes. This is the same discipline as the multi-stage builds in C12, applied to CI machines.

**Credential reference, not credential.** The YAML contains `${GITEA_PASSWORD}`; the value arrives as a container environment variable from the orchestrator's secret store. A pull request reviewer sees the reference, never the secret. (Environment variables are visible to anyone with access to the container's configuration, so for production use a file or secrets provider that JCasC supports, and keep the server's keys protected.)

## 7. Technical demonstration

All commands are for Ubuntu Server 24.04 with Docker Engine and Compose v2. The output blocks show the *shape* of what you should see; version numbers and timings will differ. This lesson's commands were written without a Docker host available, so they have **not been executed**: treat the first real run as part of the lab and report differences.

### 7.1 The Compose file

```yaml
name: c11lab11
services:
  gitea:
    image: gitea/gitea:1.27.3
    environment:
      GITEA__security__INSTALL_LOCK: "true"
      GITEA__database__DB_TYPE: sqlite3
      GITEA__webhook__ALLOWED_HOST_LIST: private
    ports: ["127.0.0.1:3000:3000"]
    volumes: ["gitea_data:/data"]
  jenkins:
    build: ./jenkins                 # FROM jenkins/jenkins:2.580.2-lts-jdk21 + plugins.txt
    environment:
      JENKINS_ADMIN_PASSWORD: ${JENKINS_ADMIN_PASSWORD:?run setup.sh first}
    ports: ["127.0.0.1:8080:8080"]
    volumes:
      - jenkins_home:/var/jenkins_home
      - ./casc:/var/jenkins_conf/casc:ro
  agent-node:
    build: { context: ./agents, dockerfile: Dockerfile.node }
    environment:
      JENKINS_URL: http://jenkins:8080
      JENKINS_AGENT_NAME: agent-node
      JENKINS_SECRET: ${AGENT_NODE_SECRET}
      JENKINS_WEB_SOCKET: "true"
volumes:
  jenkins_home:
  gitea_data:
```

Points to notice: the pinned tags; ports bound to `127.0.0.1`; the JCasC folder mounted **read-only**, so Jenkins cannot rewrite its own configuration source; `${VAR:?message}` makes Compose stop with a clear message when a required value is missing; the full file in the lab also adds health checks and a second agent.

### 7.2 Building the controller and watching JCasC load

```bash
cd ~/c11-lab11 && set -a && . ./.env && set +a
docker compose up -d --build jenkins
docker compose logs -f jenkins | grep -iE 'casc|configuration-as-code|fully up|WARNING|SEVERE'
```

Expected lines (shape):

```text
jenkins-1  | ... INFO  i.j.p.casc.ConfigurationAsCode#init: Configuration as Code ...
jenkins-1  | ... INFO  jenkins.InitReactorRunner$1#onAttained: Completed initialization
jenkins-1  | ... INFO  hudson.lifecycle.Lifecycle#onReady: Jenkins is fully up and running
```

Verify the result from outside, with the API (an API request with the admin password):

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8080/api/json          # anonymous
curl -s -u "admin:$JENKINS_ADMIN_PASSWORD" 'http://localhost:8080/api/json?tree=numExecutors,mode'
```

```text
403
{"_class":"hudson.model.Hudson","mode":"EXCLUSIVE","numExecutors":0}
```

The first command proves anonymous access is refused (some versions answer 401 or redirect to the login page; any refusal is correct). The second proves the executor count and node mode come from your YAML.

If the YAML has an error, the log shows a line from the Configuration as Code plugin naming the unknown attribute. Fix, then reload without restarting: Manage Jenkins, then "Configuration as Code", then "Reload existing configuration".

### 7.3 Recording the plugin versions you actually run

A plugin list with only IDs rebuilds different servers on different days. Record what the controller has, then commit that as the pinned list:

```bash
curl -s -u "admin:$JENKINS_ADMIN_PASSWORD" \
  'http://localhost:8080/pluginManager/api/json?depth=1&tree=plugins[shortName,version]' \
| python3 -c "
import json, sys
for p in sorted(json.load(sys.stdin)['plugins'], key=lambda p: p['shortName']):
    print(p['shortName'] + ':' + p['version'])" > plugins.lock.txt
head -3 plugins.lock.txt
```

```text
ant:<version>
antisamy-markup-formatter:<version>
apache-httpcomponents-client-4-api:<version>
```

(The Python conversion was run on sample JSON of this shape during authoring; the real list comes from your controller. The first names above are an example of the alphabetical order, not a promise of which plugins are present.) Use `plugins.lock.txt` as the `--plugin-file` for the next build. The list includes dependencies, which is what an exact rebuild needs. When you update, change the list in a pull request, rebuild, and run the check script before anything else.

### 7.4 Credentials reference and a job created by code

```yaml
credentials:
  system:
    domainCredentials:
      - credentials:
          - usernamePassword:
              scope: GLOBAL
              id: gitea-brewadmin
              username: brewadmin
              password: ${GITEA_PASSWORD}
jobs:
  - script: >
      pipelineJob('orders-api-test') {
        authenticationToken('brewbase-lab')
        definition {
          cpsScm {
            scm {
              git {
                remote {
                  url('http://gitea:3000/brewadmin/orders-api.git')
                  credentials('gitea-brewadmin')
                }
                branch('*/main')
              }
            }
            scriptPath('Jenkinsfile')
          }
        }
      }
```

`authenticationToken` enables the "trigger builds remotely" URL `/job/orders-api-test/build?token=brewbase-lab`. The token only names the job; the *caller* must still be a user who may build it, which is why the webhook sends credentials. A pipeline defined by `cpsScm` reads its `Jenkinsfile` from the repository, so the pipeline itself is under version control as well.

### 7.5 The Gitea side: webhook with an Authorization header

```bash
AUTH="Basic $(printf 'admin:%s' "$JENKINS_ADMIN_PASSWORD" | base64 -w0)"
curl -fsS -u "brewadmin:$GITEA_PASSWORD" -H 'Content-Type: application/json' \
  -d "{\"type\":\"gitea\",\"active\":true,\"events\":[\"push\"],
       \"authorization_header\":\"$AUTH\",
       \"config\":{\"url\":\"http://jenkins:8080/job/orders-api-test/build?token=brewbase-lab\",\"content_type\":\"json\"}}" \
  http://localhost:3000/api/v1/repos/brewadmin/orders-api/hooks
```

Flags: `-f` fail on HTTP errors, `-sS` quiet but show errors, `-u` basic authentication to Gitea, `-H` content type, `-d` the JSON body. The `authorization_header` field is sent by Gitea with every delivery. This is a lab shortcut: an admin password in a webhook is acceptable on a private laptop and not on a shared server. In production use a dedicated low-privilege user with an API token, or the Gitea plugin (C11-L12).

### 7.6 Proving "configured as code"

```bash
docker compose rm -sf jenkins && docker compose up -d jenkins
curl -s -u "admin:$JENKINS_ADMIN_PASSWORD" 'http://localhost:8080/api/json?tree=numExecutors,jobs[name]'
```

```text
{"_class":"hudson.model.Hudson","jobs":[{"_class":"org.jenkinsci.plugins.workflow.job.WorkflowJob","name":"orders-api-test"}],"numExecutors":0}
```

The container was destroyed and recreated; image, plugins and YAML gave the same configuration. Build history stays because the volume was kept. Try the experiment again with `docker compose down -v` (delete the volume) to see what you lose: history, API tokens, and the secrets agents need.

### 7.7 Common errors in this demonstration

- `The Jenkins version ... is older than required by plugin ...` during `docker compose build`: a plugin in `plugins.txt` needs a newer core than your tag. Use the newer LTS tag, or pin an older plugin version.
- `docker compose up` says `required variable JENKINS_ADMIN_PASSWORD is missing`: you did not load `.env` (`set -a; . ./.env; set +a`), or use `docker compose --env-file`.
- Agent logs `java.lang.UnsupportedClassVersionError`: the agent's Java is older than the class files it receives. Use the `-jdk21` agent image.
- Agent logs `Unauthorized` or a 403 while connecting: wrong secret, or the node name does not match the JCasC node.
- Gitea webhook delivery says the host is not allowed as a webhook target: `ALLOWED_HOST_LIST` is not set for private addresses.
- Browser shows a "reverse proxy set up is broken" warning: the Jenkins URL in the system settings does not match the URL you used. Set `unclassified.location.url`.

## 8. Hands-on lab

**C11-LAB11: Jenkins, agents and Gitea from one Compose file** (tier: local-containers, free, about 90 to 120 minutes). Full instructions: `labs/LAB11_Jenkins_Agents_And_Gitea_From_One_Compose_File/README.md`.

Summary: `setup.sh` prepares a folder with the Compose file, the controller and agent Dockerfiles, a *starter* `casc/jenkins.yaml` with four TODOs, and a Gitea server that already holds the `orders-api` stand-in repository. You complete the JCasC file (zero executors, local realm, no anonymous access, two inbound agents, a credentials reference and a job), start the controller, register the agents, add the webhook, and push a commit that runs a test job on `agent-node`. Finally you destroy and recreate the controller and confirm that the configuration returns.

Quick start (Ubuntu 24.04 with Docker and Compose v2):

```bash
cd labs/LAB11_Jenkins_Agents_And_Gitea_From_One_Compose_File
bash setup.sh        # starter files, passwords in ~/c11-lab11/.env, Gitea seeded
# complete ~/c11-lab11/casc/jenkins.yaml, build, start; or: bash solution.sh
bash check.sh        # PASS/FAIL lines
bash cleanup.sh      # removes containers, volumes, images and the folder
```

**Honest status.** `lab.yaml` declares `automation: partial`. The scripts passed `bash -n` and the YAML files parse; the Compose, Jenkins and Gitea steps have **not** been executed on a Docker host. Details most likely to need adjustment on a first run: the plugin set resolving against the pinned core, the agent toolchain images (Node.js and .NET SDK copied into the inbound-agent image), and the exact JNLP descriptor format used to read each agent's secret.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | How to check and fix |
|---|---|---|
| Jenkins will not start, log mentions an unsupported Java version | Old Jenkins on Java 17 or older, or a `-jdk17` tag | Use a `-jdk21` (or Java 25) tag; DEP-39 |
| Builds run on the controller | Executors left at the default, or the pipeline uses `agent any` | `numExecutors: 0`, `mode: EXCLUSIVE`, and labels in the Jenkinsfile |
| Settings changed in the UI disappear after a restart | JCasC re-applies the file | Change the YAML, not the UI; treat the UI as read-only for managed settings |
| All history and agents are gone after recreating | The volume was deleted or never mounted | `docker volume ls`; mount `jenkins_home` at `/var/jenkins_home` |
| Agent never connects | Wrong `JENKINS_URL` from the agent's point of view, wrong secret, name mismatch | Agent container log; the URL must be reachable *from the agent* (`http://jenkins:8080`, not `localhost`) |
| `plugins.txt` build downloads different versions each month | IDs without versions | Pin from a recorded list (section 7.3) |
| Webhook "does nothing" | Private addresses blocked in Gitea, wrong URL, no authorisation, or the job has no remote trigger token | Gitea: webhook "Recent deliveries"; Jenkins: the system log; test with `curl` |
| Environment variable not substituted in JCasC (shows literally `${...}`) | The variable is not set in the container | `docker compose exec jenkins env | grep PASSWORD` (do not paste output into tickets) |
| Anonymous users can read jobs | `allowAnonymousRead: true` or no authorisation strategy | Section 4.7; verify with an unauthenticated `curl` |
| Loop of 403 when a script POSTs | CSRF crumb missing | Use an API token with basic auth, or fetch a crumb; never disable CSRF protection |

**Debugging order:** container logs (`docker compose logs jenkins`) -> the JCasC lines -> Manage Jenkins, then System Log -> the node's log page -> the agent container's log -> the network path (names, URL, ports).

## 10. Best practices

- Pin the controller image, the agent images and the plugins; change them one at a time in a pull request.
- Run LTS, on a supported Java (21 or 25). Re-check the support policy before every upgrade.
- Keep the controller at zero executors; build only on agents, with the smallest toolchain each build needs.
- Put `plugins.txt`, `jenkins.yaml`, the Dockerfiles and the Compose file in Git; keep secrets out of them and inject by reference.
- Persist `JENKINS_HOME` on a named volume and back it up (C11-L14); never back up `plugins/`, `workspace/` or caches.
- Install few plugins; read a plugin's security advisories and maintenance status before adding it.
- Prefer inbound WebSocket agents for containers; disable the legacy TCP agent port if unused.
- Authenticate everyone, authorise by role, leave CSRF protection on, and keep the web port on localhost or behind TLS.
- Use webhooks, not polling, and give the webhook user the least privilege that can start the job.
- Treat the controller as disposable: if rebuilding it is scary, the configuration is incomplete.

## 11. Knowledge check

Answers are in `exercises/L11_answers.md`.

1. **(Multiple choice)** Which statement about executors is correct?
   a) An executor is a plugin  b) An executor is a slot on a node that runs one build at a time  c) The controller must have at least one executor to work  d) Executors are created by webhooks

2. **(Multiple choice)** A team's `Dockerfile` begins `FROM jenkins/jenkins:lts-jdk17`. In 2026 what is the right conclusion?
   a) Fine, Java 17 is the baseline  b) Wrong: current LTS needs Java 21 or 25, and the floating tag is not reproducible  c) Fine if the agents use Java 21  d) Only the tag name matters

3. **(Conceptual)** Give three reasons not to run builds on the controller and say which one you consider most serious.

4. **(Scenario)** After restarting, the Jenkins UI no longer shows the system message an admin typed on the System page last week, but the YAML in Git has a different one. Explain what happened and what the admin should do.

5. **(Conceptual)** Compare inbound WebSocket agents with SSH agents on network requirements and credentials. Which is better for containers on a laptop, and why?

6. **(Scenario)** A Gitea push does not start a build. Gitea's delivery log says the target host is not allowed. What is the cause and what is the fix? What is the second likely failure once that is fixed, given that anonymous access is disabled?

7. **(Practical)** Write the JCasC fragment that gives the controller zero executors, creates a local user `admin` whose password comes from the environment variable `JENKINS_ADMIN_PASSWORD`, and forbids anonymous reading.

8. **(Practical)** Write one `plugins.txt` line that pins the Git plugin to a version, and explain how you would obtain a trustworthy version number for it.

9. **(Conceptual)** Name four things in `JENKINS_HOME` that must be backed up and two that should not. Why does "configuration as code" not remove the need to back up?

10. **(Scenario)** A new agent container exits with `UnsupportedClassVersionError`. Name the most probable cause and the fix.

## 12. Practical assignment

**Scenario.** The Brewbase platform team wants a Jenkins they can rebuild from Git in ten minutes. Deliver the repository for it.

**Requirements.** Complete **C11-LAB11** and in addition:

1. `jenkins.yaml` sets zero executors, node mode `EXCLUSIVE`, a local realm without self-signup, no anonymous read, and defines agents `agent-node` and `agent-dotnet` (inbound, WebSocket). It contains no secret values (only `${...}` references); show with `grep` that there is none.
2. The Dockerfile pins the Jenkins tag; `plugins.lock.txt` is generated from your running controller (section 7.3) and is used by the Dockerfile.
3. The Compose file binds both published ports to `127.0.0.1` and mounts the JCasC folder read-only.
4. A push to Gitea produces a build on `agent-node`; capture the console line that names the agent.
5. Destroy and recreate the controller container and show (command and output) that the system message, executors and job return.
6. Write `NOTES.md` (under 300 words): what you would put in the backup, what you would never back up, and one risk of each plugin you installed that you cannot justify (remove it if so).
7. `bash check.sh` prints PASS for every check.

Acceptance: all checks pass, no secrets appear in the repository, the recreate experiment is shown, and `NOTES.md` justifies the backup list. Hints: `exercises/L11_hints.md`. Reference solution: `exercises/L11_solution.md`.

## 13. Lesson summary

- A Jenkins installation is one **controller** (configuration, history, UI) plus **agents** (build machines) that provide **executors**; features come from **plugins**. Labels route work.
- Builds must not run on the controller: set zero executors and exclusive mode.
- Current LTS needs **Java 21 or 25**; Java 17 and older are unsupported (DEP-39). Pin the image tag; do not commit `latest` or floating `lts`.
- `JENKINS_HOME` holds all state; mount it on a volume, back up history, tokens and credentials, never `plugins/` or workspaces.
- Install plugins from a list with `jenkins-plugin-cli`; pin versions from a recorded list; the tool resolves dependency chains.
- **JCasC** (`jenkins.yaml`, `CASC_JENKINS_CONFIG`) describes security, agents, credentials references and jobs, applied at each start; secrets are `${VAR}` references.
- Inbound WebSocket agents need only an outbound HTTP connection; SSH agents need controller-to-agent reachability.
- Harden first: no anonymous access, authorisation strategy, CSRF protection on, agent-to-controller security (always on), controller not exposed in plain HTTP.
- Gitea plus webhooks gives a local push-triggered CI source; allow private webhook hosts deliberately and authorise the call.

**Next:** C11-L12 writes declarative Jenkinsfiles and multibranch pipelines on these agents.

## 14. Further learning

All optional.

- **Jenkins User Documentation** (Jenkins project, CD Foundation): installing with Docker, the Java support policy, the Configuration as Code plugin pages and system administration guides. https://www.jenkins.io/doc/
- **Jenkins Zero to Hero** (Abhishek Veeramalla, community): a free project and videos showing an end-to-end Jenkins pipeline with Docker agents; check tool versions against section 4.2 before following it. https://github.com/iam-veeramalla/Jenkins-Zero-To-Hero
- **OWASP Top 10 CI/CD Security Risks** (OWASP Foundation): the risk categories behind the hardening in section 4.7. https://owasp.org/projects/top-10-cicd-security-risks
