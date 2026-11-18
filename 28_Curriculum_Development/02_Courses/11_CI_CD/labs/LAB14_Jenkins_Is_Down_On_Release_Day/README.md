# C11-LAB14: Jenkins is down on release day

**Tier:** local-containers. **Cost:** free. **Time:** 90 minutes. **Automation:** partial, broken-start (see `lab.yaml`).

## Objective

A fault script breaks the Jenkins stack after an "upgrade". Find and fix five problems, restore one deleted job and its history from a backup, and write an incident note with prevention steps. Success: `agent-node` is online, queued builds complete, the restored job's history is intact, and the note lists prevention steps.

## Environment and prerequisites

- The **C11-LAB11 stack running with its solution applied** (and no other lab's leftovers you care about). Docker Engine, Compose v2, `curl`, `python3`. About 1 GB of free disk.
- Lesson C11-L14. Free; no accounts. Use a throwaway stack: the script deletes a job and writes into the Jenkins volume.

## Steps

1. `bash setup.sh`. It builds a job history, takes a backup (`~/c11-lab14/jenkins-home.tgz`) and injects the faults. It prints only what is broken in general terms; the causes are yours to find.
2. **Observe.** Open http://localhost:8080 (admin password in `~/c11-lab11/.env`). Note what the main page, Manage Jenkins and the Nodes page say. Write down the symptoms before touching anything.
3. **Diagnose with evidence.** For each symptom use the lesson's method: the agent's container log, the controller log (`docker compose logs jenkins`), the plugin manager page, the job's console output, and `du` inside the volume. Record the evidence for each cause in `~/c11-lab14/INCIDENT.md`.
4. **Fix** each cause with the smallest safe change (do not approve a sandbox signature to make a job pass; do not delete the whole volume).
5. **Restore** the deleted job and its history from the backup, extracting only that job's folder.
6. **Prove recovery** with `bash check.sh`, and finish `INCIDENT.md` (impact, causes, recovery, at least three prevention steps).

`bash solution.sh` applies the reference recovery and writes a model note.

## Validation

`bash check.sh` must **fail** right after `setup.sh` and pass after recovery. It checks: `agent-node` online; the incompatible plugin removed; the disk hog removed; `orders-api-test` back with at least one build in history; the `release-notes` job has a successful build; the queue is empty; `INCIDENT.md` has a prevention section with at least three bullets.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `setup.sh` fails at the crumb request | The controller is not running or the password in `.env` is wrong | `docker compose ps`; log in at the UI |
| The old agent container exits at once | It is meant to fail on Java 11; read `docker logs c11lab14-old-agent` | That is the symptom to diagnose |
| `check.sh` says the job has no history after you restored | The folder was extracted but the controller was not reloaded | Restart the controller or use Manage Jenkins, Reload Configuration from Disk |
| Restored job owned by root | Files extracted by the Alpine container as root | `chown -R 1000:1000 jobs/<name>` inside the volume |

## Cleanup

```bash
bash cleanup.sh        # removes the fault leftovers and ~/c11-lab14; LAB11's cleanup.sh removes the stack
```

## Stretch goals

- Automate the nightly backup with a script that excludes `plugins/`, `war/`, `workspace/`, `caches/` and `logs/`, and verify it by restoring into a second container.
- Add a build discarder through JCasC job definitions so the disk hog cannot return.
- Capture a thread dump of a stuck build with `jstack` or the `/threadDump` page and describe what you see.
