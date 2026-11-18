# C11-LAB13: orders-api from commit to production with Jenkins

**Tier:** local-vm. **Cost:** free (Jenkins stack in containers, Nexus from C11-LAB06, two Ubuntu 24.04 VMs). **Time:** 3 to 4 hours. **Automation:** manual, with controller-side helper scripts (see `lab.yaml`).

## Objective

Build the complete `orders-api` pipeline on Jenkins using a shared library: test, scan with Trivy, publish the image to Nexus, deploy to the staging VM, smoke test, approval by a named user, deploy the same digest to the production VM, and notify a webhook receiver. Success: one build log shows every stage, production runs exactly the digest tested in staging, a non-approver cannot approve, and a second concurrent build waits for the lock.

## Environment

- The C11-LAB11 stack with the solution applied and the C11-LAB12 multibranch organisation folder (so `main` builds of new repositories are discovered).
- **Nexus Repository CE from C11-LAB06** with an npm hosted repository and a Docker hosted repository (HTTP connector on port 8082 in this lab) and a user `jenkins` with push rights. The Jenkinsfile uses the placeholder `nexus.lab.test:8082`: map that name to the Nexus host on the Jenkins agents and VMs (`/etc/hosts` or `extra_hosts`), or change `REGISTRY` in the Jenkinsfile.
- **Two Ubuntu 24.04 VMs** `staging` (192.168.56.11) and `production` (192.168.56.12), reachable from the Jenkins host. Use any addresses and edit the Jenkinsfile to match.
- 8 GB of RAM free for the whole setup is comfortable. Everything is free and local.
- Pinned tags used: `aquasec/trivy:0.76.2` (checked 2026-11-17); the stand-in Node.js app image `node:24-bookworm-slim`.

## Steps

1. **Controller side.** `NEXUS_PASSWORD=<password of the Nexus user jenkins> bash setup.sh`. It generates an SSH key pair, adds users `alice` (approver) and `bob`, a `docker`-labelled agent, the credentials (`nexus-docker`, `staging-ssh`, `prod-ssh`) and the global library `brewbase-lib` (tag `v1`, from Gitea) through JCasC, starts a webhook receiver at `http://webhook:9000/hook` and prints the public key.
2. **Prepare each VM.** Copy `files/vm/prepare_vm.sh` to the VM and run `sudo bash prepare_vm.sh "<public key>" "nexus.lab.test:8082"`. Then, on each VM, `sudo -u deploy docker login nexus.lab.test:8082` with a **pull-only** Nexus account (note where Docker stores that credential and why a pull-only account matters).
3. **Read the library and the Jenkinsfile** in `~/c11-lab13/brewbase-lib` and `~/c11-lab13/orders-api`. Answer: which step refuses tags? Where is the digest captured? What does `lock` protect, and what does `milestone` do?
4. **Run it.** In the Gitea organisation folder of LAB12 trigger a scan; the `orders-api` `main` job starts. Watch: Test, Build once (build, Trivy scan, push to Nexus, digest), Deploy staging, smoke test, the **input** prompt.
5. **Approval rules.** Log in as `bob` and try to approve (refused). Log in as `alice` and approve with a change reference. Watch production deploy and the smoke test.
6. **Concurrency.** While a build waits at the approval prompt, push another commit. The second build must wait for the `orders-api-deploy` lock (or be superseded by the milestone). Describe what you saw in `NOTES.md`.
7. **Evidence.** `bash check.sh` (set `STAGING_URL` and `PROD_URL`). Download the two `deployment-*.json` artifacts from the build.
8. **Break and fix (optional).** Push a change with a known HIGH vulnerability base image or tag and see the Trivy gate stop the build before anything is published.

## Validation

`bash check.sh` verifies: both hosts answer `/version`; both report a digest reference (`@sha256:`); both report the **same** digest; the webhook received a staging and a production deployment record. The approval refusal, the concurrency behaviour and the single build log are verified by you with screenshots or log excerpts (see the assignment in the lesson).

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Library brewbase-lib not found` | Library not loaded from Gitea, or tag `v1` missing | Manage Jenkins, System, Global Trusted Pipeline Libraries; `git ls-remote` for the tag |
| `docker: command not found` in Build once | The job ran without the `docker` label | Agent `agent-docker` online? `docker ps` on the host for `c11lab13-agent-docker` |
| `http: server gave HTTP response to HTTPS client` on push | Registry is plain HTTP and the Docker daemon lacks `insecure-registries` | Add it to the host daemon (lab only) and restart Docker |
| `Permission denied (publickey)` in Deploy | Public key not installed on the VM, wrong user | `prepare_vm.sh`; `ssh -i ... deploy@host` manually |
| Trivy fails the build | A HIGH or CRITICAL finding with a fix is available | Read the report; update the base image tag; do not widen the gate to pass |
| Smoke test fails with the old digest | The container was not recreated | On the VM: `docker compose -f /opt/orders-api/compose.yaml ps`; `cat /opt/orders-api/current.txt` |
| Approve button missing for alice | `submitter` names a different user or the user lacks Job/Build | Compare the user id with the `submitter` value |
| Webhook record missing | Receiver not reachable from the agent's network | `docker logs c11lab13-webhook`; the agent must be on `c11lab11_default` |

## Cleanup

```bash
bash cleanup.sh        # controller side
```

Destroy the VMs and Nexus data with your hypervisor / C11-LAB06's cleanup.

## Stretch goals

- Add a rollback stage that redeploys `previous.txt` from the VM when the production smoke test fails.
- Replace the plain-HTTP registry with TLS from a local CA (C04).
- Turn `Release` into a library step `releaseTo(environments: [...])`.
