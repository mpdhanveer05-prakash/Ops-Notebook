# C11-L22 Practical assignment: hints

Try the task first. Open one hint at a time.

<details><summary>Hint 1: the switch</summary>

Write the new upstream into `nginx/conf.d/active.conf.tmp` and `mv` it over `active.conf`. Then `docker compose exec -T nginx sh -c 'nginx -t && nginx -s reload'`. If the switch "works" but the public version does not change, run `docker compose exec nginx cat /etc/nginx/conf.d/active.conf` to see what the container sees.
</details>

<details><summary>Hint 2: verify from outside</summary>

Loop 20 times over `curl -fs http://127.0.0.1:8080/version`, extract the version with `sed -n 's/.*"version": "\([^"]*\)".*/\1/p'`, count mismatches, and return non-zero if any.
</details>

<details><summary>Hint 3: a second gate</summary>

For a latency gate use `curl -s -o /dev/null -w '%{time_total}' http://127.0.0.1:$port/orders` and compare with `awk`. To create a build that violates it, rebuild with `./build-image.sh v3-slow INVENTORY_LATENCY_MS=800`.
</details>

<details><summary>Hint 4: the concurrency guard</summary>

At the top of `cmd_release`: `exec 9>state/lock; flock -n 9 || { echo "another release is running"; exit 1; }`. The lock is released when the script exits.
</details>

<details><summary>Hint 5: the runbook</summary>

Use five headings: Release, Roll back, Public version did not change (list the three things to check: router config in the container, reload result, other layers), Warm period (how long and why), Cannot be rolled back.
</details>
