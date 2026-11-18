# C11-L21 Practical assignment: hints

Try the task first. Open one hint at a time.

<details><summary>Hint 1: the migrations</summary>

A rename is two or three migrations, not one: an expand file (add nullable `status`, copy from `status_text`) and a much later contract file. The index is an expand step (`CREATE INDEX` on the new column). Put the word `contract` in the contract file's name so the lab's runner refuses it by default.
</details>

<details><summary>Hint 2: the compatibility check</summary>

Copy `compat_test.py` and add a function for each application version: the previous version uses `status_text`; v2.4 writes both columns. Run both after each migration and decide which result you expect before you run it.
</details>

<details><summary>Hint 3: rollout.sh</summary>

Skeleton per replica: `render <others>`, `sleep`, set the new tag in `.env`, `docker compose up -d --no-deps --force-recreate apiN`, `wait_ready`, `render <all>`. On a failed `wait_ready`: put the old tag back, recreate, `render <all>`, `exit 1`. Always `set -euo pipefail`.
</details>

<details><summary>Hint 4: the readiness change</summary>

Build the bad version with `./build-image.sh v3-bad DROP_READINESS=true`. A replica of it is alive (`/healthz` is 200) and not ready (`/readyz` is 503); your gate must look at `/readyz`.
</details>

<details><summary>Hint 5: the release plan</summary>

Give each stage an owner and a failure action: migrate (expand) fails: stop, nothing deployed; deploy fails the gate: the script rolls the replica back; verify fails: roll back by redeploying the previous tag; contract: a separate change, with the earliest date set by the longest-lived consumer.
</details>
