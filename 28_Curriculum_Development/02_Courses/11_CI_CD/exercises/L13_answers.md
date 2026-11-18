# C11-L13 A complete CI/CD pipeline in Jenkins: knowledge check answers

1. **c.** Files in `vars/` named after the step (`deployToHost.groovy` defining `call`) become global steps. `src/` holds classes you import, `resources/` holds non-Groovy files read with `libraryResource`; `lib/` has no special meaning.

2. **b.** The text after `@` is a Git ref (tag, branch or commit) of the library repository. Pinning a tag lets you release the library like software and upgrade pipelines deliberately.

3. Build the artifact one time, publish it under an immutable identity, and deploy that identical artifact to every environment. If production rebuilds from the same commit, anything not fixed by the commit can differ: a base image tag that moved, a dependency without a lock, a different tool version, a transient build error. Then the artifact that passed testing is not the artifact running in production, and the test evidence no longer applies.

4. The smoke test should verify that (1) the service answers its health endpoint, (2) `/version` (or an image identifier in the response) equals the version or digest the pipeline **just deployed**, not only that some version answers, and (3) the new container is actually running the new image (for example that the container was recreated: compare `IMAGE_REF` or `docker compose ps`). Credit also a retry window for start-up and a clear failure when retries end. An exit status of the deploy command alone proves little.

5. ```groovy
   stage('Approve production') {
     agent none
     options { timeout(time: 30, unit: 'MINUTES') }
     input {
       message 'Deploy this exact image to production?'
       ok 'Deploy'
       submitter 'alice,prod-approvers'
       submitterParameter 'APPROVER'
     }
     steps {
       script { env.APPROVED_BY = env.APPROVER }
       echo "approved by ${env.APPROVED_BY}"
     }
   }
   ```
   `agent none` avoids holding an executor, `timeout` releases the prompt and any lock, `submitterParameter` captures the approver, and copying it to `env` lets later stages read it.

6. `lock(resource: 'orders-api-deploy')` makes build 58 wait in the queue while build 57 holds the lock (57 holds it while waiting for approval), so the two cannot interleave in the environments. `milestone` marks points: when 58 reaches the milestone before staging, builds older than 58 that have not yet passed it are cancelled; that keeps the newest commit as the one that proceeds and prevents an old build deploying after a new one. Together: stale builds are cancelled, and the remaining ones are serialised.

7. A tag can be re-pointed to different content (by mistake, by a retag, or by an attacker with push rights), so deploying `orders-api:1.0.57` could run something other than what was tested. A digest is the hash of the exact image manifest: if someone moves the tag later, a host pulling by the old digest still gets the original bytes (or fails if the content was deleted), never different content. Therefore refusing tags forces the safe form.

8. The criticism is correct: one key valid on both VMs means anyone who obtains it (a compromised build, a leaked credential) can reach production through staging's credential. Also, the `deploy` user in the `docker` group is root-equivalent. Change: separate key pairs per environment, stored in separate credentials usable only by the stage that needs them (production's only in protected, approved stages), restrict the key in `authorized_keys` (source address, forced command), pin host keys, and consider an agent on the host or a pull-based deployment instead.

9. `trivy image --exit-code 1 --severity HIGH,CRITICAL --ignore-unfixed <image>`. `--exit-code 1` makes the command fail the stage when matching vulnerabilities exist (the default exit code is 0 even with findings); `--severity HIGH,CRITICAL` counts only those levels; `--ignore-unfixed` skips vulnerabilities for which no fixed version exists, which you cannot act on (track them separately with an expiry).

10. The build should still be **successful**: the deployment happened and was verified. The notification failure should be reported (a warning or a visible message), not turned into a failed deployment. Evidence that remains: the `deployment-production.json` record archived with the build, the build log, the smoke-test output, `/version` on the host, and `current.txt` on the VM. The record can be re-sent later.

11. The Docker client tried HTTPS against a registry that speaks plain HTTP. Lab fix: add the registry to `insecure-registries` in `/etc/docker/daemon.json` on the machine that pushes (and on the pullers) and restart Docker. It is not acceptable on a shared network because traffic and credentials cross the network in clear text and anyone can impersonate the registry; use TLS with a certificate the clients trust.
