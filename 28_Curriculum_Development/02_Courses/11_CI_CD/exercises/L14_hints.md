# C11-L14 Operating and troubleshooting Jenkins: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: observe before you touch</summary>

Write the symptoms down first: what the front page, Manage Jenkins and the Nodes page say, and what is in the queue. Each symptom will map to one cause. Do not restart the controller yet; a restart can hide evidence.
</details>

<details>
<summary>Hint 2: the offline agent</summary>

`docker ps -a` shows the lab's old agent container exited. `docker logs c11lab14-old-agent` has the reason. Compare its Java with the controller's: the real agent in the Compose project uses a `-jdk21` image.
</details>

<details>
<summary>Hint 3: the failed plugin and the disk</summary>

The log lines at start-up and the plugin manager's failed list name the plugin and the version it needs. For the disk, `du -xh --max-depth=1` on the volume points at one directory that is not a job. Check what it is before you remove it.
</details>

<details>
<summary>Hint 4: the rejected job</summary>

Read the console output: the rejected signature is in the exception message. Ask what the script wants (a host name) and find a step that does it on the agent. Resist the Approve button.
</details>

<details>
<summary>Hint 5: restore one job</summary>

List the archive first: `tar tzf jenkins-home.tgz | grep orders-api-test | head`. Stop the controller, extract only `./jobs/orders-api-test`, fix ownership to UID 1000, start the controller, and check the build list through the API.
</details>

<details>
<summary>Hint 6: restore_test.sh</summary>

Start a second `jenkins/jenkins` container (same tag) on another port with an empty named volume, extract the backup into that volume, and wait for `/login`. The restored instance has no JCasC security unless you mount the same casc folder, so use the API with the credentials you configured, or mount it read-only. Remove the test container and volume at the end.
</details>
