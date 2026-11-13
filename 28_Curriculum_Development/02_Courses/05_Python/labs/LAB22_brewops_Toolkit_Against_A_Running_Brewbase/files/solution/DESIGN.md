# brewops design note

## Requirement and acceptance criteria

On-call engineers need one command that tells them whether Brewbase is healthy, finds orders the kitchen never picked up, flags an elevated 5xx rate and tells the team once when something breaks. It must run unattended from a timer and be installable from a wheel.

Acceptance: `health` exits 1 and names the failing service when readiness drops or the worker crashes; `stuck` finds PENDING orders older than 30 minutes across all pages; `logs` treats exactly 1.0 percent as acceptable and counts malformed lines; `run` alerts once per problem and again after recovery and recurrence; an unreachable webhook never crashes a run.

## Module boundaries

`checks` (HTTP probes), `logs` (parsing), `stuck` (orders API client and the pure `find_stuck` decision), `notifier` (webhook and deduplication), `config` (file plus environment) and `cli` (parsing arguments, wiring, exit codes). Every check returns the same `Result(name, ok, detail)`, so the CLI and the notifier handle all checks uniformly and a new check is one new function.

## Choices and why

- **requests, not urllib:** the course already uses it, handles timeouts and errors predictably, and the extra dependency is one pinned package. A zipapp with no dependencies would have justified urllib; we ship a wheel.
- **Threads for health checks:** the probes wait on the network, so a small thread pool turns four sequential two-second timeouts into one. The stuck and log checks run once, in sequence, because there is nothing to overlap and sequential code is easier to debug at 02:00. Async would add a runtime model for four requests.
- **Errors become failed Results:** an unreachable service is the thing we are looking for, so it must not raise. Only misconfiguration raises, and it exits 2 so that "Brewbase is broken" (1) and "brewops is broken" (2) are never confused.
- **Deduplication in a JSON file:** the job is stateless between runs, so the state lives in one small file. A corrupt file costs at most one repeated alert, so the code starts clean rather than failing.
- **Time is a parameter:** `main(argv, now)` and `find_stuck(orders, now)` take the clock from outside, so tests pin 02:00 and boundaries are exact.
- **Secrets only from the environment:** the token and webhook URL are never read from the file and never logged.
