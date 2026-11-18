# C11-L13 A complete CI/CD pipeline in Jenkins: reference solution and marking notes

The reference pipeline is `labs/LAB13_Orders_Api_From_Commit_To_Production_With_Jenkins/files/orders-api/Jenkinsfile`, with the library in `files/brewbase-lib/` (tag `v1`) and the receiver in `files/webhook/receiver.py`. `setup.sh` loads them into the lab. The scripts passed `bash -n` and the receiver was run locally; the pipeline itself was **not** run against Jenkins, Nexus, Trivy or VMs.

## Expected evidence

| Requirement | Evidence |
|---|---|
| 1. Library by tag | `@Library('brewbase-lib@v1') _`; the steps `deployToHost`, `smokeTest`, `notifyDeployment` appear in the console |
| 2. One build log | Stage view: Test, Build once, Release (Deploy staging, Approve production, Deploy production); the scan and push lines in the log |
| 3. check.sh | `PASS` for both hosts, the digest form, equality of the digests and both webhook records |
| 4. Approver | `bob` receives no Deploy button or a refusal; `alice` approves; the record `deployment-production.json` contains `"approver": "alice"` |
| 5. Concurrency | Console lines `Trying to acquire lock on [orders-api-deploy]` for the second build, or a cancellation message caused by a newer build reaching a milestone |
| 6. Failing gate | Trivy table with findings and exit code 1; Nexus shows no new version; the build stops before `docker push` |
| 7. RELEASE.md | See model |

## Model RELEASE.md (about 200 words)

Identities: the commit SHA identifies source; the tag `1.0.<build>` names the image for people; the digest `sha256:...` returned by `docker inspect` after the push is what staging and production run (`IMAGE_PINNED`), and what `/version` reports as `image`. Rollback: on the production VM, `cat /opt/orders-api/previous.txt`; then run `bash /tmp/deploy-compose.sh orders-api <previous digest reference> 8081` as the deploy user (or run the pipeline's deploy step with that digest), and confirm `/version`. Risks of the SSH design: (1) a single key authorises both environments, so a leak of the staging path reaches production; mitigation: separate keys per environment, with the production key usable only in the approved stage and restricted in `authorized_keys`. (2) The deploy user is in the docker group, which is root-equivalent; mitigation: a dedicated host with only this workload, a forced command that allows only the deploy script, or an agent on the host. Trust-on-first-use host keys are a third risk: pin `known_hosts`.

## Marking notes

- Check that **both hosts report the same digest** and that the learner can point to the line in the log where the digest was captured.
- Deployments by tag, a second build step in the production stage, `|| true` on the scan, an approval without `submitter`, or a key written into the workspace are each a significant deduction.
- The lock/milestone explanation must distinguish the two (serialise versus cancel stale builds).
- The learner must say which steps were actually run; claims of success without log evidence do not count.
