# C11-L07 The build that only fails in CI: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the build shows 401 Unauthorized from npm</summary>

A 401 from the Nexus npm group means the CI user's token is wrong or expired. First confirm Nexus is running: `curl -s http://localhost:8081/service/rest/v1/status`. If it is, test the token manually: `curl -s -u "ci-user:$(cat ci-token.txt)" http://localhost:8081/service/rest/v1/repositories`. If you get 401, the token stored in the environment variable does not match the token in Nexus. Regenerate the Nexus token and update the environment variable.
</details>

<details>
<summary>Hint 2: internal package ETARGET — the version exists in Nexus but npm cannot find it</summary>

This is a group member order problem. The npm group checks members in order; if the proxy (`npm-proxy`) appears before the hosted repo (`npm-hosted`) and the proxy returns a 404 from `registry.npmjs.org`, the group stops checking. Reorder the group: `npm-hosted` must come first so internal packages are found before the proxy queries upstream.
</details>

<details>
<summary>Hint 3: image push hangs or times out</summary>

A full blob store causes Nexus to return 503 on writes (but sometimes still accepts reads from cache). Check disk: `docker exec nexus df -h /nexus-data`. If usage is above 90%, the blob store is full. Free space by deleting unused components in the Nexus UI (Browse → component → Delete), running a cleanup task (System → Tasks → "Delete unused components"), or expanding the Docker volume. After freeing space, the push should succeed.
</details>

<details>
<summary>Hint 4: how to write the incident note</summary>

For each of the three faults, write one paragraph covering: what the symptom was (error message, step), what the scope was (all jobs? one runner?), what had changed since the last green build, how you reproduced it, what the root cause was, what you changed to fix it, and what prevents it next time (checklist item, alert, documentation).
</details>
