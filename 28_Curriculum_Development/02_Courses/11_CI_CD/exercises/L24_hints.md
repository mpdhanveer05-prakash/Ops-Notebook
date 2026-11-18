# C11-L24 Practical assignment: hints

<details><summary>Hint 1: find the stale configuration</summary>

Compare three things: the host file, the file in the container, and `nginx -T`. Then read how `switch.sh` writes the file and what happens to its exit status when `nginx -t` fails.
</details>

<details><summary>Hint 2: the fixes for the router</summary>

Move the file into `nginx/conf.d/`, delete the single-file mount, remove the extra `include` from `nginx/main/nginx.conf`, add `worker_shutdown_timeout` there, and make `switch.sh` restore the old file when `nginx -t` fails. Recreate the router with `docker compose up -d --force-recreate nginx`.
</details>

<details><summary>Hint 3: the analysis</summary>

Run the two queries by hand in Prometheus. Compare the label `job` in the real series with the one in the script. Replace the faulty analysis with `tools/analyze.py` and pass `--job orders-api`; confirm a wrong `--job` now fails.
</details>

<details><summary>Hint 4: the registry</summary>

A tag exists if the manifest request returns a `Docker-Content-Digest` header. Refuse to publish if it does. Record `tag digest colour` after each successful release and have `rollback.sh` read the second-to-last line.
</details>

<details><summary>Hint 5: the incident note template</summary>

Title; Impact and duration; Symptom; Evidence (commands and output); Cause; Fix; Prevention (guard, owner, date); Timeline.
</details>
