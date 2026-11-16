# C12-L15 Break the machine: orders stuck in PENDING: assignment hints

Open one hint at a time, only after a real attempt. The hints name families of fault and the places to look; they do not name the four faults.

<details>
<summary>Hint 1: how to start</summary>

Do not restart anything. Reproduce the symptom with a few `curl` calls and write down what works (is the order created? does the page load?) and what does not. Then run `docker compose ps -a` and note every service whose state is not `Up (healthy)`, including services that are missing or only `Created`. Open `docker compose events --since 10m` in a second terminal so you can see the order of events while you work.
</details>

<details>
<summary>Hint 2: following the path</summary>

Two symptoms, two stretches of the path. "Intermittent 502" lives between `web` and `orders-api`: read `docker compose logs --since 5m web` and `orders-api` side by side with timestamps. "Orders stuck in PENDING" lives after the `201`: is the worker running at all? What does it log? What does it wait for? Check one hop per row of your evidence table.
</details>

<details>
<summary>Hint 3: a service that is missing</summary>

If the `worker` is in state `Created`, ask what it waits for: `docker compose config` shows its `depends_on` conditions. The dependency in question is running but is not **healthy**. Look at its health log with `docker inspect --format '{{json .State.Health}}'` and at its logs. Then ask: is the service really broken, or is its health check lying? Run the check's command yourself with `docker compose exec`.
</details>

<details>
<summary>Hint 4: a worker that runs but does nothing</summary>

Once the worker starts, read its logs from the first line. Errors repeated every couple of seconds mean it loops on a failing call; read which host name it tries. Compare it with the service names in `docker compose config --services` and with the variable the Compose file sets (`docker compose exec worker env | grep -i queue`). Remember that the fix needs the container to be recreated: `docker compose up -d`.
</details>

<details>
<summary>Hint 5: a worker that restarts</summary>

After the connection problem is gone, some orders may still never confirm and the worker's restart count rises. `docker inspect <worker container> --format 'restarts={{.RestartCount}} exit={{.State.ExitCode}}'` and the worker's log lines around each restart show what ends the process. Compare the environment of the worker with a healthy configuration: is a failure-injection variable present?
</details>

<details>
<summary>Hint 6: the 502s</summary>

One `curl` will never show a concurrency problem. Run four requests at once: `seq 1 8 | xargs -P4 -I{} curl -s -o /dev/null -w '%{http_code}\n' -X POST -H 'Content-Type: application/json' -d '{"item":"latte","qty":1}' localhost:8080/api/orders`. Mixed `201` and `502` lines, together with `orders-api` log lines about its database access under load, point at a limit on concurrent use of the database. Look at the `environment` of `orders-api`.
</details>

<details>
<summary>Hint 7: the note and the prevention items</summary>

A cause names a service, a setting and a mechanism ("service X had setting Y, which caused Z"). For prevention, ask of each cause: what check, alert or rule would have caught it before a user did? Good items are testable and owned: "an order smoke test runs after every deploy (platform team)", "failure switches live only in `compose.faults.yaml`", "alert if any order is `PENDING` for more than one minute".
</details>
