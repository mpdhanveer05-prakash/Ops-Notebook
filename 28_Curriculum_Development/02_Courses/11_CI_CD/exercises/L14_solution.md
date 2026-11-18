# C11-L14 Operating and troubleshooting Jenkins: reference solution and marking notes

`labs/LAB14_Jenkins_Is_Down_On_Release_Day/solution.sh` applies the reference recovery and writes a model `INCIDENT.md`. The scripts passed `bash -n`; they were not run against Docker. The lab deviates from the syllabus in two recorded ways: the old agent runs Java 11, and the "full disk" is a 300 MB hog.

## Causes and fixes

| Symptom | Cause | Evidence | Fix |
|---|---|---|---|
| Builds queue, agent offline | Agent on Java 11 | `docker logs` shows the class-version error | Replace with the `-jdk21` agent from the Compose project; pin and rebuild agent images with the controller |
| Failed plugin | A plugin requires a newer core than the one running | Controller log and plugin manager | Remove or pin the plugin; never "upgrade the core to satisfy it" without testing |
| Disk usage | `old-workspaces` (300 MB) in `JENKINS_HOME` | `du -xh --max-depth=1 \| sort -h` | Remove it; add discarders and cleanup |
| `release-notes` fails | Sandbox rejects `new java.io.File` | Console exception | Use `sh 'hostname'` on the agent |
| Job missing | Deleted | Job list; backup contains `jobs/orders-api-test` | Restore that folder only, chown 1000, restart |

## Marking notes

- Each cause must be tied to evidence the learner captured, not only to the final state.
- Fixes must be the smallest safe change: no approving the signature, no deleting the volume, no restoring the whole backup over the live volume.
- `RUNBOOK.md`: upgrade with a test instance and rollback tag; backup excluding rebuildable folders and protected storage; restore-test procedure; offline-agent checklist in the order of section 4.4; disk checklist with `du` and controls.
- `restore_test.sh` must use a separate container and volume, check for the job and its history, and clean up after itself.
- Deduct if prevention items are generic ("be careful") instead of mechanisms (pinning, tests, alerts, discarders).
