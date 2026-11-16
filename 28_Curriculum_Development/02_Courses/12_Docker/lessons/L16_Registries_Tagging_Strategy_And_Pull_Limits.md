---
id: C12-L16
course: C12
module: C12-M6
title: Registries, tagging strategy and pull limits
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C12-L09]
environment: local-containers
cost: "Free. The lab runs two registries locally; a free Docker Hub or GitHub account is optional for the stretch goals."
tools: ["Docker Engine 26 or newer with Compose v2 (or Podman 5 with the docker CLI alias)", "openssl, curl, jq, Python 3", "Ubuntu 24.04 (VM, WSL2 or native) or another Linux host"]
diagrams: [C12-D13]
labs: [C12-LAB16]
deprecations: [DEP-42, DEP-53]
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Registries, tagging strategy and pull limits

## 1. Lesson introduction

At 17:40 on a Friday the Brewbase team merges a fix to `orders-api`. The pipeline builds an image, tags it `latest` and pushes it. The deploy host pulls `latest` and the fix goes live. On Monday a second developer pushes a half-finished branch, also tagged `latest`. At 02:00 the deploy host restarts after a kernel update, pulls `latest` again and quietly starts running the half-finished branch. Nobody changed the deployment; the tag moved underneath it.

A different Monday: the deploy host cannot pull anything. The error says `unauthorized: authentication required`, then `manifest unknown`, then `x509: certificate signed by unknown authority`, then `no matching manifest for linux/amd64`. Four messages, four different causes, and all four look like "Docker is broken" to a beginner.

Both stories are about the **registry**, the server that stores images between the build and the run. In the earlier lessons you built images and ran them on the machine that built them. Real systems build in one place and run in another, so the registry sits on the critical path of every deployment. This lesson teaches you to:

- name an image precisely (registry, repository, tag, digest);
- authenticate safely, with tokens and credential helpers instead of passwords;
- run your own TLS registry and understand why trust is a certificate question, not a Docker setting you can switch off;
- design a tagging scheme that makes a deployment reproducible, and know when to deploy by digest;
- stay within Docker Hub's pull limits with authentication and a pull-through cache;
- read the four classic pull and push errors and fix each one.

**The problem this lesson solves:** a deployment is only repeatable if the image it names is unambiguous, reachable and trusted. Tags that move, credentials that leak, and hosts that cannot reach or trust the registry are the three most common reasons a correct image fails to run.

## 2. Prerequisites

- C12-L09 (BuildKit and Buildx): multi-platform builds, which is where an image index with several platforms comes from. The lab's fourth fault is a platform mismatch.
- [C12-L11](L11_Container_Networking_Port_Publishing_And_Service_Discovery.md): user-defined networks and container name resolution. The lab joins several containers to one network.
- C12-L06 or earlier: what an image is made of (manifest, config, layers). A short refresher is in section 4.2.
- Comfort with Linux files, `chmod`, and running `curl` against an HTTPS URL (C02, C04).

**Self-check:**

1. What is the difference between an image and a container? (An image is the read-only template; a container is a running or stopped instance created from it.)
2. What does a TLS certificate prove? (That the server holds a private key matching a certificate issued by an authority the client trusts, for the name the client asked for.)
3. What does `docker run nginx` do if the image is not present locally? (It pulls it from the default registry, Docker Hub, then runs it.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Push and pull images to Docker Hub, GitHub Container Registry and a self-hosted registry with authenticated clients.
2. Design a tagging scheme (semantic version, Git SHA, immutable release tags) and justify when to deploy by digest.
3. Configure a pull-through cache or registry mirror to stay within Docker Hub pull limits.
4. Diagnose unauthorized, manifest unknown, platform mismatch and TLS trust errors when pulling or pushing.

## 4. Conceptual explanation

### 4.1 Four words: registry, repository, tag, digest

An image reference has up to four parts, and the full grammar is:

```text
[REGISTRY[:PORT]/]REPOSITORY[:TAG][@DIGEST]
```

| Part | What it is | Example |
|---|---|---|
| **Registry** | A server that speaks the OCI distribution API and stores images | `ghcr.io`, `registry:5000`, `docker.io` |
| **Repository** | A named collection of related image versions inside a registry; often `owner/name` | `brewbase/orders-api` |
| **Tag** | A human-readable, **movable** label that points to one image (or one multi-platform index) | `1.4.0`, `latest` |
| **Digest** | The SHA-256 hash of the image's manifest bytes; **cannot** point to anything else | `sha256:` followed by 64 hex characters |

Some shorthand matters because it hides the structure. If you write `nginx`, Docker reads it as `docker.io/library/nginx:latest`: the default registry is Docker Hub, the namespace `library` is reserved for the "Docker Official Images", and the default tag is `latest`. If you write `brewbase/orders-api`, the registry is still Docker Hub. A registry name is recognised because the first path element contains a dot or a colon, or is `localhost`. That is why `ghcr.io/brewbase/orders-api` goes to GitHub and `brewbase/orders-api` goes to Docker Hub.

A **tag** is a pointer stored by the registry. Anyone with push rights can move it to a different image, so `orders-api:1.4.0` can mean different content on different days. A **digest** is not a pointer: it is the hash of the content, so the same digest always returns exactly the same manifest, and therefore exactly the same layers. This difference is the entire basis of the tagging strategy in section 4.5.

### 4.2 What the registry stores, in one page

Recall from the lesson on images that an image is a manifest that lists a configuration blob and an ordered list of layer blobs. A registry stores two kinds of objects:

- **Blobs**, addressed by digest: layers and config files.
- **Manifests**, addressed by digest and, optionally, by tag: the small JSON documents that name the blobs.

A multi-platform image adds a third idea, the **image index** (also called a manifest list): a manifest whose entries are other manifests, each marked with an operating system and CPU architecture. When you pull `nginx:1.27` on an x86-64 Linux host, the client fetches the index, picks the entry for `linux/amd64`, fetches that manifest, then fetches its blobs. So a single tag has **one digest for the index** and **one digest per platform**. When someone says "the digest", ask which one.

The protocol is the OCI distribution specification, an HTTP API under `/v2/`. You can see it with `curl`:

```bash
curl -s --cacert ca.crt -u labuser https://registry:5000/v2/_catalog
curl -s --cacert ca.crt -u labuser https://registry:5000/v2/brewbase/orders-api/tags/list
```

The first lists repositories, the second lists tags. Pushing is a sequence of blob uploads followed by a manifest `PUT`, which is why a push that fails halfway leaves unreferenced blobs behind that the registry must later garbage-collect.

### 4.3 Where images live: the registry landscape

| Registry | Typical use | Notes |
|---|---|---|
| **Docker Hub** (`docker.io`) | Public base images, open-source projects | Default registry; anonymous and authenticated pull limits apply (4.7) |
| **GitHub Container Registry** (`ghcr.io`) | Images next to the source code on GitHub | Images are named `ghcr.io/OWNER/NAME`; Actions workflows can authenticate with the job token |
| **Cloud registries**: Amazon ECR, Azure Container Registry, Google Artifact Registry | Images next to the cloud runtime that pulls them | Authenticate with the cloud identity; usually offer tag immutability, scanning and replication |
| **Harbor** | Self-hosted registry for a company | Projects, roles, replication, scanning, retention and immutability rules in one product |
| **`registry` (distribution)** | A minimal local or private registry | One container, no UI; what the lab uses; no user management beyond a password file |

Public repositories can be pulled without logging in; private ones need credentials for both pull and push. As a rule of thumb, the registry should be **close to the thing that pulls** (same cloud region or same network) and **under the same access control** as the rest of the deployment platform. The cloud-specific details belong to the cloud courses; here the commands are the same on all of them, because they all speak the same API. Only the login step differs.

### 4.4 Logging in: credentials, helpers and tokens

`docker login REGISTRY` stores a credential so that later pulls and pushes can be authenticated. Where it goes matters.

```bash
echo "$REGISTRY_TOKEN" | docker login ghcr.io -u brewbase-ci --password-stdin
```

Linux command (Bash). `--password-stdin` keeps the secret out of the shell history and out of `ps` output, which `-p TOKEN` does not. Expected output:

```text
Login Succeeded
```

By default the credential is saved in `~/.docker/config.json` under `auths`, in a field `auth` that holds `base64(user:secret)`. **Base64 is encoding, not encryption**: anyone who can read that file can recover the secret. Docker warns about this when no credential store is configured. Better options, set with `credsStore` or `credHelpers` in the same file, hand the secret to the operating system's secret store (the macOS keychain, the Windows credential manager, `secretservice` or `pass` on Linux). On a CI runner there is usually no desktop keyring, so the practice is different: give the job a **short-lived token** and make sure the `config.json` lives in a throwaway directory that is deleted after the job (`DOCKER_CONFIG=$(mktemp -d)`).

Prefer tokens to passwords everywhere:

- **Docker Hub** personal access tokens, with a scope (read-only, read-write) and an expiry you can revoke without changing your account password.
- **GitHub** personal access tokens with the `read:packages` or `write:packages` scope, or, inside a workflow, the automatic job token.
- **Cloud registries** exchange the cloud identity for a short-lived registry token.

Never put a token in a Dockerfile, a Compose file or a repository. `docker logout REGISTRY` removes the stored credential; do it on shared machines.

### 4.5 A tagging strategy that makes deployments repeatable

A good scheme answers two questions: "which build is this?" and "can I be sure it is the same one tomorrow?". Three kinds of tags together do that.

| Tag kind | Example | Moves? | Used for |
|---|---|---|---|
| **Full semantic version** | `1.4.0` | Never, by policy | A release; what a person says in a ticket |
| **Git commit** | `sha-3f9c2ab` (short SHA) | Never, one commit equals one build | Tracing a running container to the exact source |
| **Floating minor or major** | `1.4`, `1` | Yes, to the newest patch | Consumers who want patch updates automatically |
| **`latest`** | `latest` | Always | Humans trying something out; **not** a deployment reference |

Semantic versioning means `MAJOR.MINOR.PATCH`: increase MAJOR for incompatible changes, MINOR for compatible additions, PATCH for compatible fixes. The tool that builds the images should derive tags from Git, not from a person typing them. A release pipeline typically pushes the SHA tag on every merge and adds the semantic version tags when a Git tag such as `v1.4.0` is created.

**Immutable tags.** A convention ("we never move `1.4.0`") is weaker than a rule enforced by the registry. Several registries offer tag immutability, either per repository or by name pattern, which makes the registry reject a second push to an existing tag. Check what your registry offers and switch it on for release tags; keep floating tags in a separate repository or pattern if the registry cannot mix both.

**When to deploy by digest.** Even an immutable tag depends on the registry honouring the rule. A digest is verified by the client: Docker recomputes the hash of what it downloads and refuses content that does not match. Deploy by digest when reproducibility or security matters more than readability: production, rollbacks, audit trails, and anywhere a signature or scan result is attached to a specific digest. The form is:

```text
ghcr.io/brewbase/orders-api:1.4.0@sha256:<64 hex characters>
```

When both are present, Docker uses the digest and ignores the tag, so the tag is kept only as a comment for humans. Record the digest at the moment you push (the `docker push` output prints it) and put it in the deployment definition. The digest of an index differs from the digest of each platform manifest; deploy by the **index** digest so the same reference works on both amd64 and arm64 hosts.

### 4.6 Running your own registry, and why TLS is not optional

The `registry` image from the distribution project is a registry in one container. Configuration is by environment variables named after the config file's structure: `REGISTRY_HTTP_TLS_CERTIFICATE` sets `http.tls.certificate`, and so on.

```bash
docker run -d --name registry -p 5000:5000 \
  -v "$PWD/certs:/certs:ro" -v "$PWD/auth:/auth:ro" \
  -e REGISTRY_HTTP_TLS_CERTIFICATE=/certs/server.crt \
  -e REGISTRY_HTTP_TLS_KEY=/certs/server.key \
  -e REGISTRY_AUTH=htpasswd -e REGISTRY_AUTH_HTPASSWD_REALM=lab \
  -e REGISTRY_AUTH_HTPASSWD_PATH=/auth/htpasswd \
  registry:2
```

Linux command (Bash). Flags: `-v ...:ro` mounts files read-only; the three `REGISTRY_AUTH...` variables require a username and a bcrypt password from an `htpasswd` file. Without TLS the registry would send passwords and layers in clear text, and Docker refuses to talk plain HTTP to a registry unless you explicitly list it as insecure.

**How a client decides to trust a registry.** The server presents a certificate. The client checks that it names the host you typed, that it has not expired, and that it chains to an authority in the client's trust store. A self-signed or private CA certificate fails the last check, producing `x509: certificate signed by unknown authority`. There are three responses, in order of preference:

1. **Use a certificate from a CA the clients already trust**, for example a public CA or your company's CA that is already installed on every host.
2. **Add your private CA to the Docker daemon's trust for that registry only**: copy the CA certificate to `/etc/docker/certs.d/HOST:PORT/ca.crt`. No daemon restart is needed. Other tools use their own trust, so `curl` and `skopeo` need the CA too.
3. **Mark the registry insecure** in `daemon.json` (`"insecure-registries": ["HOST:PORT"]`). This switches off certificate verification for that registry, so anyone on the path can impersonate it. It is acceptable on a laptop and a mistake anywhere else. It also hides real problems: Docker documents that registries in the loopback range (127.0.0.0/8) are **treated as insecure by default**, so a TLS lab against `localhost` may never show the certificate error. The lab therefore uses a separate "deploy host" container on a user-defined network, where the registry has a real name and the trust problem is real.

### 4.7 Pull limits, authentication and the pull-through cache

Docker Hub limits how many image pulls a client can make in a window. The course research (DEP-42) records the rule in force as 100 pulls per six hours for anonymous clients (counted per source address) and 200 per six hours for a free personal account, with higher limits on paid plans; it also records that stricter hourly limits announced for 2025 were never enforced. Treat the numbers as something to **verify on Docker's current page** before you design around them, because they have been announced, changed and corrected in the past. When the limit is reached, pulls fail with `toomanyrequests: You have reached your pull rate limit`.

Two things matter in practice:

- A CI farm or an office behind one NAT address shares the anonymous allowance. Ten runners can use it up in a morning.
- A pull counts per **manifest request**, not per layer, so a large image costs the same as a small one, and checking for updates (`docker pull` of a tag you already have) counts too.

The solutions are, in order: **authenticate** (a service account or token raises the allowance and makes it per account instead of per address); **pin and cache** images you use often in your own registry; and run a **pull-through cache** (a registry in proxy mode). The cache is configured with the upstream address in `REGISTRY_PROXY_REMOTEURL`. When a client asks the cache for an image it does not have, the cache pulls it from the upstream once, stores it, and answers later requests from disk. For Docker Hub images the Docker daemon can be told to use the cache automatically with `registry-mirrors` in `daemon.json`:

```json
{
  "registry-mirrors": ["https://mirror.lab.test:5000"]
}
```

The mirror setting applies to **Docker Hub images only**; images from `ghcr.io` or any other registry must be named through the cache explicitly, or have a cache of their own. A cache is also a resilience measure: images already in it can still be pulled while the upstream is down.

**What changed.** Older material mentions **Docker Hub Automated Builds**, where Hub built an image from a repository on every push. That feature is deprecated and scheduled for removal (DEP-53); build in your own CI pipeline and push the result. Older material also shows the `registry:2` image with the legacy schema 1 manifest; current registries and clients speak OCI and Docker schema 2.

## 5. Architecture and working principles

### 5.1 The flow of a push, a cached pull and a digest check

The diagram follows one release from the CI runner to the deploy host, with a pull-through cache in front of the origin registry.

```mermaid
%% C12-D13 Push pull and pull-through cache flow
%% Used in: C12-L16. Alt text: A sequence diagram with a CI runner, a deploy host, a pull-through cache and an origin registry. The runner authenticates and pushes blobs then a manifest to the origin; the deploy host asks the cache for the manifest by digest, the cache fetches it from the origin on the first request and later answers from its own storage.
sequenceDiagram
    participant CI as CI runner
    participant O as Origin registry
    participant C as Pull-through cache
    participant D as Deploy host
    CI->>O: GET /v2/ (no credentials)
    O-->>CI: 401 with WWW-Authenticate
    CI->>O: authenticated request with token
    O-->>CI: 200 OK
    CI->>O: PUT layer blobs and config blob
    CI->>O: PUT manifest as tag 1.4.0 and tag sha-3f9c2ab
    O-->>CI: 201 Created with Docker-Content-Digest
    Note over D: Deployment names the image by digest
    D->>C: GET manifest by digest (TLS, CA trusted)
    alt first request, not cached
        C->>O: GET manifest and blobs by digest
        O-->>C: manifest and blobs
        C-->>D: manifest and blobs, stored on cache disk
    else already cached
        C-->>D: manifest and blobs from cache disk
    end
    D->>D: verify sha256 of manifest equals the digest requested
```

*Figure C12-D13. A push to the origin, then a digest pull through a cache: the first request fills the cache, later requests are served locally, and the client verifies the hash.*

1. The client first calls `/v2/` without credentials. A registry that needs authentication answers `401` and a `WWW-Authenticate` header saying how to authenticate; the client retries with its credential or a token it obtained from a token service. A wrong or missing credential ends here as `unauthorized`.
2. The runner uploads each layer and the config blob, skipping any blob the registry already holds. The upload is addressed by digest, which is why two images that share a base layer store it once.
3. The manifest is uploaded last. A tag is just a name attached to that manifest, so a second tag costs one small request. The registry replies with the manifest digest in the `Docker-Content-Digest` header; this is the value to record.
4. The deploy host asks the cache for the image by digest. The connection is TLS; the deploy host must trust the cache's certificate. A missing trust here is `x509`.
5. On the first request the cache has nothing, fetches manifest and blobs from the origin, stores them and answers. Later requests are served from the cache's disk and cost the upstream nothing.
6. The client hashes the manifest it received and compares it with the digest it asked for. A mismatch aborts the pull. This verification is why a digest reference is stronger than a tag reference even through an untrusted cache.

**Alt text:** a push from a CI runner to an origin registry followed by a pull by digest through a pull-through cache, which fetches from the origin once and then serves from disk.

### 5.2 Anatomy of the four failures

Each failure happens at a different step of the flow, and the message says which one. That is the whole diagnostic method: **match the message to the step**.

| Message (shortened) | Step that failed | Meaning | Fix |
|---|---|---|---|
| `unauthorized: authentication required` / `denied: requested access to the resource is denied` | 1, the credential check | No credential, an expired token, a token without the needed scope, or a private repository you cannot read. Docker Hub also answers *denied* for a repository that does not exist under your namespace when you try to push | Log in with the right account and a token with pull or push scope |
| `manifest unknown` / `not found` | 3 and 4, finding the manifest | The registry is reachable and you are authenticated, but nothing has that name, tag or digest: a typo in the repository, a tag that was never pushed or was garbage-collected, or a digest from another registry | Compare the exact reference with `tags/list`; check upper and lower case, hyphens and the registry host |
| `x509: certificate signed by unknown authority` / `certificate is valid for X, not Y` | Before step 1, the TLS handshake | The client does not trust the issuer, or the certificate does not name the host you used | Install the CA for that registry, or issue a certificate with the right name (a SAN entry) |
| `no matching manifest for linux/amd64 in the manifest list entries` (Docker) or `no image found in image index for architecture amd64` (skopeo) | 4, choosing the platform | The tag points to an index that has no entry for your OS and architecture | Build and push a multi-platform image, or pull the platform you really need with `--platform` |

Two more messages appear often. `toomanyrequests` is the pull limit of section 4.7; it is a quota, not a fault in your configuration. `http: server gave HTTP response to HTTPS client` means the registry speaks plain HTTP while the client expects TLS; the cure is to put TLS on the registry, not to loosen the client.

### 5.3 Retention and cleanup

A registry never forgets by itself. Every CI build that pushes a `sha-` tag adds a manifest, and deleting a tag does not delete the blobs it pointed to: the registry must run **garbage collection** to remove blobs that no manifest references. Plan retention in advance:

- keep every release tag (`1.4.0`) for as long as you support that release;
- keep SHA tags for a limited time, for example the last N builds or the last 30 days, and always keep the SHA tags of anything currently deployed;
- delete untagged manifests (the old target of a moved tag) after a grace period.

Hosted registries offer lifecycle rules that do this for you. With the `registry` image you enable deletion (`REGISTRY_STORAGE_DELETE_ENABLED=true`), delete by digest through the API, and run `registry garbage-collect` while no pushes are happening. The cost of not doing it is a disk that fills slowly, and a registry that stops accepting pushes the night of a release.

### 5.4 OCI artifacts in a registry: a preview

A registry stores blobs and manifests; the OCI specifications let a manifest describe things other than a container image. Helm charts, software bills of materials and signatures can be pushed as **OCI artifacts** and attached to an image by referring to its digest. This is why a digest is the right anchor for a signature: it names exactly one content. Signing is covered in C21; here it is enough to know that your registry may already hold more than images, and that retention rules must treat those attachments as part of the image they describe.

## 6. Real-world engineering examples

**Example 1: the Friday `latest`.** The story in section 1 is common. The fix has three parts: the pipeline pushes `sha-<short>` for every merge and `1.4.0` for releases; the deployment manifest names the SHA or version, never `latest`; and the registry rejects overwriting `1.4.0`. A later incident review can then answer "what ran at 02:00?" with one command, because the container's image digest is recorded.

**Example 2: the build farm that hit the pull limit.** A team builds ten services in parallel on six runners behind one office address. Each build starts with `FROM node:22-slim`, each pull is a manifest request, and the shared anonymous allowance is gone before lunch, so builds fail with `toomanyrequests` at random. The fix is layered: the runners log in with a token for a service account; a pull-through cache on the build network answers the repeated base-image requests; and the team copies the three base images they depend on into their own registry so that a build does not depend on the public service being available.

**Example 3: the arm64 laptop and the amd64 server.** A developer on an Apple-silicon laptop builds and pushes `orders-api:1.4.0`. The image runs on every laptop and fails on the amd64 servers with `exec format error` or a platform mismatch, because only the arm64 variant was pushed. The cure belongs in the build (a multi-platform build, covered in the BuildKit lesson), and the diagnosis uses `docker buildx imagetools inspect` to list the platforms behind a tag.

**Example 4: the leaked token.** A developer pastes a registry token into a Compose file that is then committed. The registry audit shows a pull from an unfamiliar address. The response: revoke the token (a scoped, expiring token makes this a five-minute task), issue a new one to the pipeline's secret store, and remove the file from history. The lesson is that long-lived passwords for registry access turn a small mistake into an account compromise.

*These are illustrative scenarios, not reports about named organisations.*

## 7. Technical demonstration

All commands in this section run on **Ubuntu 24.04 with Docker Engine** and use a throwaway directory. Nothing here needs an account. The outputs shown are the shapes you should see; digests and sizes will differ on your machine, so they appear as placeholders.

### 7.1 Create a private CA and a certificate for the registry

```bash
mkdir -p ~/reg-demo/{certs,auth} && cd ~/reg-demo
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj "/CN=Brewbase Lab CA" \
  -keyout certs/ca.key -out certs/ca.crt
openssl req -newkey rsa:2048 -nodes -subj "/CN=registry" \
  -keyout certs/server.key -out certs/server.csr
printf 'subjectAltName=DNS:registry,DNS:localhost\n' > certs/san.ext
openssl x509 -req -in certs/server.csr -CA certs/ca.crt -CAkey certs/ca.key \
  -CAcreateserial -days 30 -extfile certs/san.ext -out certs/server.crt
```

The first command creates a self-signed **certificate authority** valid for 30 days. The next creates a key and a signing request for the name `registry`. The `san.ext` file adds a *subject alternative name*: modern clients check the SAN list, not the common name, so a certificate without the right SAN fails with `certificate is valid for X, not Y`. The last command signs the request with the CA. Expected output ends with:

```text
Certificate request self-signature ok
subject=CN = registry
```

### 7.2 Create a password file and start the registry

```bash
docker run --rm --entrypoint htpasswd httpd:2.4 -Bbn labuser 'lab-only-password' > auth/htpasswd
docker network create regnet
docker run -d --name registry --network regnet -p 127.0.0.1:5443:5000 \
  -v "$PWD/certs:/certs:ro" -v "$PWD/auth:/auth:ro" \
  -e REGISTRY_HTTP_TLS_CERTIFICATE=/certs/server.crt \
  -e REGISTRY_HTTP_TLS_KEY=/certs/server.key \
  -e REGISTRY_AUTH=htpasswd -e REGISTRY_AUTH_HTPASSWD_REALM=lab \
  -e REGISTRY_AUTH_HTPASSWD_PATH=/auth/htpasswd registry:2
```

`htpasswd -Bbn` prints one line `user:bcrypt-hash` (`-B` selects bcrypt, `-b` takes the password from the command line, `-n` prints instead of writing a file). The password here is a throwaway for a local lab and must never be reused. `-p 127.0.0.1:5443:5000` publishes the registry on the loopback address only. Expected result: the container ID, then `docker ps` shows `registry` as `Up`.

Test the three states of the front door with `curl`:

```bash
curl -s -o /dev/null -w '%{http_code}\n' https://localhost:5443/v2/
curl -s -o /dev/null -w '%{http_code}\n' --cacert certs/ca.crt https://localhost:5443/v2/
curl -s -o /dev/null -w '%{http_code}\n' --cacert certs/ca.crt -u labuser:lab-only-password https://localhost:5443/v2/
```

```text
000
401
200
```

`000` with `curl: (60) SSL certificate problem` is the trust failure (curl does not know the CA). With the CA but no credentials the answer is `401`; with both, `200`. The three results are exactly the three stages of failure in section 5.2.

### 7.3 Push with tags, read the digest, then pull by digest

Docker treats `localhost:5443` as insecure by default, so for this loopback demonstration the push works without installing the CA. (In section 7.5 the trust problem becomes visible.)

```bash
echo 'lab-only-password' | docker login localhost:5443 -u labuser --password-stdin
docker pull busybox:1.36
for t in 1.4.0 sha-3f9c2ab; do docker tag busybox:1.36 localhost:5443/brewbase/orders-api:$t; docker push localhost:5443/brewbase/orders-api:$t; done
```

Expected output (the second push reuses everything):

```text
The push refers to repository [localhost:5443/brewbase/orders-api]
...: Pushed
1.4.0: digest: sha256:<digest> size: <size>
...: Layer already exists
sha-3f9c2ab: digest: sha256:<digest> size: <size>
```

Both tags print the **same digest**: two names, one manifest. Capture the digest and use it:

```bash
DIGEST=$(docker inspect --format '{{index .RepoDigests 0}}' localhost:5443/brewbase/orders-api:1.4.0)
echo "$DIGEST"
docker image rm localhost:5443/brewbase/orders-api:1.4.0 localhost:5443/brewbase/orders-api:sha-3f9c2ab
docker pull "$DIGEST"
```

`RepoDigests` lists `repository@digest` entries and exists only after a push or a pull. The pull by digest prints `Digest: sha256:...` and the same digest as before. If a registry returned different content, Docker would refuse it.

### 7.4 List the registry from the outside

```bash
curl -s --cacert certs/ca.crt -u labuser:lab-only-password https://localhost:5443/v2/_catalog
curl -s --cacert certs/ca.crt -u labuser:lab-only-password https://localhost:5443/v2/brewbase/orders-api/tags/list
```

```text
{"repositories":["brewbase/orders-api"]}
{"name":"brewbase/orders-api","tags":["1.4.0","sha-3f9c2ab"]}
```

This is the exact view a pull sees. When you debug `manifest unknown`, run the second command first.

### 7.5 Start a pull-through cache and see the trust error for real

```bash
docker run -d --name cache --network regnet -p 127.0.0.1:5444:5000 \
  -v "$PWD/certs:/certs:ro" -v "$PWD/certs/ca.crt:/etc/ssl/certs/lab-ca.crt:ro" \
  -e SSL_CERT_FILE=/etc/ssl/certs/lab-ca.crt \
  -e REGISTRY_HTTP_TLS_CERTIFICATE=/certs/server.crt \
  -e REGISTRY_HTTP_TLS_KEY=/certs/server.key \
  -e REGISTRY_PROXY_REMOTEURL=https://registry:5000 \
  -e REGISTRY_PROXY_USERNAME=labuser -e REGISTRY_PROXY_PASSWORD=lab-only-password registry:2
```

The cache is the same image in proxy mode. `SSL_CERT_FILE` makes the Go program inside the container trust our private CA so it can talk to the origin; `REGISTRY_PROXY_USERNAME` and `REGISTRY_PROXY_PASSWORD` are the credentials the cache uses upstream, so clients of the cache need none. Now pull from the cache from another container that does **not** trust the CA:

```bash
docker run --rm --network regnet quay.io/skopeo/stable:latest \
  inspect docker://cache:5000/brewbase/orders-api:1.4.0
```

```text
FATA[0000] ... tls: failed to verify certificate: x509: certificate signed by unknown authority
```

Mount the CA and tell skopeo where it is, and the same command succeeds:

```bash
docker run --rm --network regnet -v "$PWD/certs:/trust:ro" quay.io/skopeo/stable:latest \
  inspect --cert-dir /trust docker://cache:5000/brewbase/orders-api:1.4.0
```

A JSON document with `Digest`, `Architecture` and `Layers` is printed. Check the cache's catalogue with `curl --cacert certs/ca.crt https://localhost:5444/v2/_catalog`: it now lists the repository the cache fetched from the origin. (The skopeo tag `latest` moves; in real use, pin it. The commands for Podman are the same with `podman` instead of `docker`.)

### 7.6 Clean up

```bash
docker rm -f registry cache && docker network rm regnet && rm -rf ~/reg-demo
docker logout localhost:5443
```

**Common errors.** `curl: (60)` means `curl` lacks `--cacert`. `htpasswd: command not found` means you ran it on the host instead of inside the `httpd:2.4` container. `Error response from daemon: Get "https://localhost:5443/v2/": ... unauthorized` after a push attempt means you did not log in. A cache that answers `404` for everything usually has a wrong `REGISTRY_PROXY_REMOTEURL` or cannot trust the origin's certificate; read `docker logs cache`.

## 8. Hands-on lab

**C12-LAB16: Break the machine: the deploy host cannot pull** (tier: local-containers, free, about 75 to 90 minutes). Full instructions: `labs/LAB16_Break_The_Machine_The_Deploy_Host_Cannot_Pull/README.md`.

Summary: `setup.sh` starts a TLS registry with a password and a pull-through cache on a private Docker network, publishes a stand-in `brewbase/orders-api` image under semver and SHA tags, and then installs a "deploy host" (a script that runs `skopeo` in a container) that is broken in four ways: no login, a typo in the repository name, no trust for the private CA, and a tag that points to an arm64-only image index. You diagnose each from the error message, fix them one at a time, and finish by pulling **by digest through the cache**. `check.sh` runs the deploy host and checks the result.

Quick start (Linux, Bash, Docker Engine):

```bash
cd labs/LAB16_Break_The_Machine_The_Deploy_Host_Cannot_Pull
bash setup.sh        # builds ~/c12-lab16 with certs, starts two registries, installs the broken deploy host
bash ~/c12-lab16/deploy.sh   # fails: read the message, fix ~/c12-lab16/deploy.env
bash check.sh        # PASS/FAIL lines; non-zero exit until all four faults are fixed
```

`bash solution.sh` applies the reference fixes, and `bash cleanup.sh` removes the containers, the network and the working folder. **Status of this lab:** the scripts were written and syntax-checked, and their static parts (the manifest-building helper) were run on a Windows authoring machine without Docker. They have **not** been run against a container engine yet; run them on a disposable Ubuntu 24.04 VM and report differences.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `unauthorized: authentication required` | Not logged in, wrong user, or the token lacks pull scope | `docker login` or give the client an auth file; check the registry realm and the scope of the token |
| `denied: requested access to the resource is denied` on **push** | The repository path is outside your namespace, or the token is read-only | Push to `OWNER/NAME` where you have write access; use a token with write scope |
| `manifest unknown` | Typo in repository or tag, tag never pushed, wrong registry | List `tags/list`; copy the reference from the pipeline output rather than retyping it |
| `x509: certificate signed by unknown authority` | Private CA not trusted by this client | Install the CA under `/etc/docker/certs.d/HOST:PORT/` (Docker) or pass `--cert-dir` (skopeo), or use a certificate from a trusted CA |
| `x509: certificate is valid for A, not B` | The certificate has no SAN for the name used | Re-issue the certificate with `subjectAltName` containing the exact host name |
| `no matching manifest for linux/amd64` | The tag's index has no entry for this platform | Rebuild as multi-platform, or select the correct platform with `--platform` |
| `http: server gave HTTP response to HTTPS client` | Registry speaks HTTP, client expects TLS | Put TLS on the registry; do not use `insecure-registries` outside a laptop |
| `toomanyrequests` from Docker Hub | Anonymous or free quota used up | Authenticate; use a pull-through cache or your own copy of the base image |
| Pull works, but the running image is not the one you pushed | Deployed by a moved tag such as `latest` | Deploy by digest, or by an immutable tag, and log the digest |
| Registry disk fills up | Untagged manifests and unreferenced blobs accumulate | Retention rules and garbage collection (5.3) |
| `docker login` stores the secret in plain base64 | No credential helper configured | Use `credsStore`, or a temporary `DOCKER_CONFIG` directory in CI |

**Debugging method.** Do not change anything until you have matched the message to a step of the flow in 5.1: TLS (x509), credentials (unauthorized), naming (manifest unknown), platform (no matching manifest). Fix the first failing step; the next failure is the next step. This is why the lab has four faults: each hides behind the previous one.

**Debugging the lab check.** `FAIL deploy.sh exits 0` means the deploy host still fails: run it by hand and read the last line of its output. `FAIL pulled digest equals the pushed digest` means you pulled by tag, or the wrong tag; the check wants the digest recorded in `~/c12-lab16/expected.digest`. `FAIL cache holds brewbase/orders-api` means the deploy host went straight to the origin: set `DEPLOY_REGISTRY=cache:5000`.

## 10. Best practices

- **Deploy by digest** (or an immutable release tag) and record the digest of everything that runs.
- **Never deploy `latest`.** Use it only to try something by hand.
- **Generate tags from Git in the pipeline**; never type a release tag by hand.
- **Turn on tag immutability** for release tags where the registry supports it.
- **Use tokens with minimal scope and an expiry**, not account passwords, and store them in a credential helper or the CI secret store. Delete temporary Docker config directories after a job.
- **Put TLS on every registry** and distribute the CA to the clients that need it. Treat `insecure-registries` as a laptop-only setting.
- **Authenticate every pull in CI** and put a pull-through cache or a copy of your base images between the build farm and the public registry.
- **Build in your own CI**, not in a hosted "automated build" feature that is going away.
- **Write retention and garbage-collection rules** before the registry is full.
- **Keep the registry close** to the hosts that pull from it, in network distance and in access control.

## 11. Knowledge check

Answers are in `exercises/L16_answers.md`.

1. **(Multiple choice)** In the reference `ghcr.io/brewbase/orders-api:1.4.0`, which part is the repository? a) `ghcr.io`  b) `brewbase/orders-api`  c) `1.4.0`  d) `ghcr.io/brewbase`

2. **(Multiple choice)** A deployment file contains `image: brewbase/orders-api:1.4.0@sha256:<digest>`. Which does Docker use to find the image? a) the tag  b) the digest  c) both, and fail if they differ  d) whichever is newer

3. **(Conceptual)** Explain why a tag can change what a deployment runs but a digest cannot. Include what the digest is computed from.

4. **(Scenario)** The deploy host prints `x509: certificate signed by unknown authority` for `registry.corp.example:5000`. A colleague suggests adding the registry to `insecure-registries`. Give two reasons not to, and describe the correct fix for a private CA.

5. **(Scenario)** A pull fails with `manifest unknown`. You can log in, and `curl .../tags/list` shows `["1.4.0","1.4.1"]`. The deployment asks for `orders-api:1.4.01`. Diagnose, and explain what the message tells you about the earlier steps (TLS and credentials).

6. **(Scenario)** A team of 12 developers and 6 CI runners behind one office address sees random `toomanyrequests` failures during the morning. List three changes in order of effort, and say what each one fixes.

7. **(Conceptual)** Design a tagging scheme for a service that releases from the `main` branch and from Git tags. List the tags produced for commit `3f9c2ab` that is also tagged `v1.4.0`, say which tags may move, and which one a production deployment should reference.

8. **(Conceptual)** Why is the base64 value in `~/.docker/config.json` not protection for a password? Name two ways to avoid keeping a long-lived secret there.

9. **(Practical)** Write the commands to find the digest of `localhost:5443/brewbase/orders-api:1.4.0` from the registry API with `curl` (hint: the digest is a response header) and to pull the image by that digest.

## 12. Practical assignment

**Scenario.** Brewbase's deploy host at the Brighton café cannot pull the new `orders-api`. The platform lead wants it back, and wants the next incident to take minutes. Complete **C12-LAB16** and write a short runbook.

**Requirements.**

1. `bash ~/c12-lab16/deploy.sh` exits 0 and leaves the pulled image in `~/c12-lab16/pulled/`.
2. The deploy host pulls **by digest**, from `cache:5000`, and the digest equals the one recorded in `~/c12-lab16/expected.digest`.
3. Each of the four faults is fixed in `deploy.env` or its supporting files and **no `insecure` setting** is used.
4. `~/c12-lab16/runbook.md` lists, for each of the four faults, the exact error text you saw, the step of the flow where it occurred, and the fix, in your own words.
5. The runbook ends with a tagging policy of at most eight lines: which tags the pipeline pushes, which may move, and which is deployed.
6. `bash check.sh` prints PASS for every check.

Acceptance: all checks pass, and a colleague can fix a fresh copy of the broken host using only your runbook. Hints: `exercises/L16_hints.md`. Reference solution: `exercises/L16_solution.md`.

## 13. Lesson summary

- A reference is `[registry/]repository[:tag][@digest]`. Tags are movable labels; a digest is the hash of the manifest and names exactly one content.
- A registry stores blobs and manifests behind an HTTP API; a multi-platform tag points to an index with one digest per platform.
- Log in with tokens, not passwords; `--password-stdin` keeps secrets out of history; `config.json` is base64, not encryption; use a credential helper or a throwaway config directory.
- Tag every build with a SHA, every release with a semantic version, never rely on `latest`, and deploy by digest when reproducibility matters. Immutability should be enforced by the registry.
- A private registry needs TLS; trust comes from a CA the client knows. `insecure-registries` removes verification and hides real problems.
- Docker Hub limits pulls; authenticate, cache, and keep copies of your base images. The course research records 100 anonymous and 200 personal pulls per six hours; verify the current values.
- The four classic errors map to four steps: x509 (TLS), unauthorized (credentials), manifest unknown (name), no matching manifest (platform).
- Build in your own CI; Docker Hub Automated Builds are being retired.

**Next:** C12-L17 shrinks the images you now know how to ship, and measures the result.

## 14. Further learning

All optional.

- **Docker documentation** (Docker Inc.): the registry, `docker login`, and Docker Hub pages cover credential stores and usage limits; check them for the current numbers. https://docs.docker.com/
- **Docker: Building best practices** (Docker Inc.): tagging, pinning and rebuilding guidance. https://docs.docker.com/build/building/best-practices/
- **OWASP Docker Security Cheat Sheet** (OWASP Foundation): the sections on image sources and secrets. https://cheatsheetseries.owasp.org/cheatsheets/Docker_Security_Cheat_Sheet.html
