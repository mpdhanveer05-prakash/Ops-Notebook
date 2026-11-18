# C11-L24 Knowledge check: answers

1. **(b) The old file.** A single-file bind mount follows the file's identity (inode); `mv` replaces the directory entry with a new file, so the container keeps the old one. Mount the directory instead.
2. **(c).** `nginx -T` prints the configuration the running NGINX loads, from inside the container. The host file may differ from what the container sees.
3. `|| true` makes the step succeed whatever the result, so a rejected configuration looks like success while the old configuration keeps serving. The script should let a failing `nginx -t` fail the step, restore the previous file, exit non-zero, and then verify from the public port after a successful reload.
4. An empty result means no series matched; treating it as zero error means "I saw nothing" is read as "nothing is wrong". It must fail. Other causes: the target is down or not scraped yet, and the canary received no traffic (weight not applied, or a load generator not running). Also acceptable: a renamed metric or a changed label set after an upgrade.
5. (1) `curl -si localhost:8080/version | grep -i '^x-'` repeatedly: do the headers show the new version and colour? If yes, the router is right and some users are held elsewhere. (2) `docker compose exec nginx ps`: old workers "shutting down" mean long-lived connections still attached to the old colour. (3) `docker compose exec nginx nginx -T | grep -A3 'upstream orders'` and a comparison with the host file: a difference means stale configuration. Also check layers in front (CDN, client caches).
6. Checks: compare the digest behind `stable` now with the digest recorded at release (registry `HEAD` on the manifest, or `docker inspect` RepoDigests); look at the registry's recent pushes or CI logs for a push of `stable`. Changes: immutable tags (the publish step refuses to overwrite an existing tag) and deployment and rollback by digest recorded at release time; also do not use floating tags for deployment.
7. The previous version expects a column that a contract migration removed. Do not retry: the same failure will repeat. Roll forward with a fix, or restore the column if that is safe, and prevent it by separating contract migrations from the release and running the previous version's checks against the migrated schema in CI.
8. ```bash
   bad=0
   for _ in $(seq 1 20); do
     curl -fs http://127.0.0.1:8080/version | grep -q '"v2"' || bad=$((bad + 1))
   done
   [ "$bad" -eq 0 ] || { echo "VERIFY FAIL: $bad of 20 did not report v2"; exit 1; }
   ```
9. Symptom, evidence, cause, fix, prevention. A prevention item is acceptable when it is a check that the pipeline runs (or a design change that removes the fault), has an owner and a date, and can be shown to fail on a replay of the fault; "be more careful" is not acceptable.
