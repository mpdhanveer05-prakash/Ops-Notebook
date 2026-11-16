# C12-L04 Graceful and ungraceful shutdowns: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: nothing is different between the variants</summary>

Check which process is PID 1: `docker run -d --name c12-lab04-look c12-lab04:shell` and `docker top c12-lab04-look`. If PID 1 is `node` for the shell variant, the shell has optimised itself away. The lab file keeps `; echo "server exited"` on purpose so the shell has to stay alive; make sure you did not edit it.
</details>

<details>
<summary>Hint 2: how the timer works</summary>

`measure_stop.sh` waits until the container logs `listening`, then records the clock before and after `docker stop`. Do not start timing before the container is up; a stop during start-up can give odd results. Run each variant several times and take a typical value, not the best or worst.
</details>

<details>
<summary>Hint 3: the exec variant is also slow</summary>

The exec form is necessary but not sufficient. The handler in `server.js` is what makes node exit. Make sure `HANDLE_SIGTERM` is not set to `0` and that you rebuilt the image after any change (`docker build` again). `docker logs <container>` should show `SIGTERM received, closing`.
</details>

<details>
<summary>Hint 4: the init exit code</summary>

With `--init`, tini is PID 1 and the shell is its child. The shell is terminated by SIGTERM, so tini normally reports 128 + 15 = 143. Record what you see; `check.sh` only requires an integer here.
</details>

<details>
<summary>Hint 5: restart count</summary>

`--restart on-failure:2` allows two restarts after the first run, so the program runs three times and `RestartCount` ends at 2. Wait until the status is `exited` before reading it: `docker inspect --format '{{.State.Status}} {{.RestartCount}}' c12-lab04-crash`.
</details>

<details>
<summary>Hint 6: the explanation</summary>

Answer in this order: who is PID 1 in each variant; what `docker stop` sends and to whom; why the signal is ignored for the shell (no handler, PID 1 rule, never forwarded to node); what Docker does after the grace period (SIGKILL, exit 137); what changed in the exec and `--init` variants; your choice for `orders-api`.
</details>
