# C11-L21 Knowledge check: answers

1. **(b) Rolling update with readiness gating.** Recreate drops requests. Blue-green needs a full second environment, which the scenario rules out. Shadow traffic tests a version but does not release it. Rolling needs at most one replica out of service at a time.
2. **(b) Add a nullable column.** Old code ignores a column it does not know about. (a) and (c) break queries the old version runs. (d) is risky: "no longer used" was true of the code, but a report, a job or a rollback target may still read it, which is why a contract step needs an inventory of consumers and a delay.
3. **Liveness** asks whether the process is alive and not stuck; failure means restart it. **Readiness** asks whether it can serve traffic now; failure means stop sending it requests and wait (do not restart: a slow dependency would turn into a restart loop). A rolling update gates on readiness; a deployment gated on liveness would route traffic to replicas that are still starting.
4. `nginx -t` checks the new configuration first. If it fails, the `&&` stops the reload, the step fails, and the old configuration keeps running unchanged. Without the test, a failed reload could be missed (the script would carry on as if it worked). During a reload, new workers start with the new configuration and old workers finish their current requests and then exit, so existing requests are not dropped.
5. Before the deploy: (1) add nullable `item` and copy data (expand). Deploy: (2) release v2 that writes both columns. Later, separate releases: (3) release v3 that uses only `item`, then (4) drop `item_name` (contract). Dropping earlier breaks v1 or v2, and v3 cannot ship before the column is gone or relaxed (it never writes `item_name`, which is NOT NULL).
6. Check why readiness failed (read the replica's log and its `/readyz` response), whether the tag is the intended one (`/version`), whether the fault is configuration (a failure switch, a missing environment variable) or code, that the other two replicas still run the old version and are untouched, and that the proxy configuration is consistent. Retry only after the cause is fixed and the fix is in a new immutable version.
7. A contract migration usually means **roll forward**: the previous version may no longer work with the schema, and dropped data may not come back. Facts that would change the answer: a tested restore, or a reversible contract step (for example a compatibility view so the old version still works), makes rollback possible; a trivial fix with a fast pipeline strengthens roll-forward; if the fault is in configuration, neither a rollback nor a code fix may be the right action.
8. ```bash
   ok=1
   for _ in $(seq 1 30); do
     curl -fs -o /dev/null http://127.0.0.1:3101/readyz && { ok=0; break; }
     sleep 1
   done
   exit $ok
   ```
   (`curl -f` fails on HTTP errors; the loop is bounded; the exit status tells the pipeline.)
9. Any three of: **sessions** in replica memory (shared store or signed tokens); **caches** with changed formats (versioned keys or prefixes); **queue messages** in two formats (consumers accept both before producers change); **long-lived connections** such as WebSockets (drain by waiting, or force a reconnect with backoff); **files on local disk** (shared storage or object store); **scheduled jobs** that run on every replica (a single scheduler or leader election).
