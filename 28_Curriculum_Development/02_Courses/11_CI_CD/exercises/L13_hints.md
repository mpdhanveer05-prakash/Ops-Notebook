# C11-L13 A complete CI/CD pipeline in Jenkins: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: build up in layers</summary>

Do not start with the whole pipeline. Get `Test` and `Build once` green on a feature branch first (remove the `when { branch 'main' }` temporarily on a scratch copy if you must). Then add the push and capture the digest and print it. Only then add the staging deploy by hand: run `deploy-compose.sh` on the VM manually once to see what it does.
</details>

<details>
<summary>Hint 2: the digest</summary>

After `docker push`, `docker inspect --format '{{index .RepoDigests 0}}' <image>` prints `registry/repo@sha256:...`. If it prints nothing, the image was not pushed from this daemon, or you inspected a different tag. Store the pinned reference and the bare digest in `env` so later stages can use them.
</details>

<details>
<summary>Hint 3: SSH</summary>

Test the key outside Jenkins first: `ssh -i <key> deploy@<vm> docker ps`. If that works but the pipeline fails, the credential in Jenkins holds a different key, or the host key prompt is blocking (look for `Host key verification failed`). The deploy user needs to be in the `docker` group; log out and in again on the VM after adding it.
</details>

<details>
<summary>Hint 4: approvals</summary>

The `submitter` value must be the Jenkins **user ID** (`alice`), not a display name. If the Approve button is missing for everyone, check that the user may build the job. Log in with two browsers (or a private window) to test `bob` and `alice`.
</details>

<details>
<summary>Hint 5: lock and milestone evidence</summary>

Start build A and wait at the approval. Start build B. The console of B shows `Trying to acquire lock on [orders-api-deploy]` if it reached the lock, or B's predecessor is aborted with a message about a newer build passing a milestone. Copy those lines into your notes: they are your evidence.
</details>

<details>
<summary>Hint 6: the failing scan</summary>

Change the `FROM` line of the Dockerfile to an old base image tag with known vulnerabilities, push to a branch that is allowed to build, and read the Trivy table. Confirm in Nexus that the new version does not exist. Restore the Dockerfile afterwards.
</details>

<details>
<summary>Hint 7: RELEASE.md</summary>

Rollback: the previous digest is in `/opt/orders-api/previous.txt` on the VM; the deploy script accepts any digest, so rollback is the same script with that value. Risks of the SSH design to consider: one key for both environments, the docker group being root-equivalent, trust-on-first-use host keys.
</details>
