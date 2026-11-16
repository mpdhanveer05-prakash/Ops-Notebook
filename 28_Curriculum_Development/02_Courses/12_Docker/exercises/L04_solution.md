# C12-L04 Graceful and ungraceful shutdowns: reference solution and marking notes

`labs/LAB04_Graceful_And_Ungraceful_Shutdowns/solution.sh` builds the images, measures and writes `results.txt` and `explanation.md`. The values below describe the **pattern** you should see; the actual seconds are your own measurements and depend on the host.

## Expected pattern

| Variant | PID 1 | Stop time | Exit code | Why |
|---|---|---|---|---|
| `c12-lab04:shell` | `/bin/sh -c "node server.js; echo ..."` | about the grace period (default 10 s) | 137 | SIGTERM ignored by the shell, never forwarded; SIGKILL after the timeout |
| `c12-lab04:exec` | `node server.js` with handler | short (well under 3 s) | 0 | handler closes the server and exits 0 |
| `c12-lab04:shell` with `--init` | `docker-init` (tini) with the shell as child | short | usually 143 | tini forwards SIGTERM; the shell, not being PID 1, terminates by default action |
| crash loop, `on-failure:2` | `sh -c 'exit 3'` | not applicable | 3, `RestartCount` 2 | policy gives up after two restarts |

## Marking the explanation

| Point | Good answer |
|---|---|
| PID 1 | Names the shell as PID 1 in the shell variant and node in the exec variant |
| Signals | SIGTERM is sent to PID 1; PID 1 ignores signals without a handler; the shell does not forward it |
| Timeout | After the grace period Docker sends SIGKILL, which cannot be ignored, giving 137 |
| Init | tini forwards signals (and reaps zombies); the app is no longer PID 1 |
| Choice | Exec form plus a SIGTERM handler for real graceful shutdown, `--init` optional; justification relates to in-flight orders |

## Common deductions

- Quoting the lesson's 10 seconds as a measurement instead of reporting your own numbers.
- Claiming exec form alone fixes shutdown (it does not without a handler or `--init`).
- Saying SIGKILL "was sent by Docker because the container crashed".
- Leaving `Dockerfile.shell` fixed so the lint no longer flags it (the checker expects the deliberate shell-form example to remain).
- Not cleaning up (`check.sh --cleaned` fails).
