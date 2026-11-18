# C11-L22 Knowledge check: answers

1. **(b) The idle colour.** Deploying to the live colour is an in-place update with no isolation, which is what blue-green avoids.
2. **(b).** A rename inside a directory is atomic, so a reload never reads a half-written file. NGINX has no special treatment for `.tmp` files (the lab uses that name only because `conf.d/*.conf` does not match it), and a backup or speed are not the reason.
3. Any three of: `/readyz` is 200; `/version` reports the deployed version; creating an order succeeds; listing orders succeeds; a key dependency is reachable. **Creating an order** (the synthetic transaction) is the check that catches a build that starts and reports ready but cannot create orders; readiness and version checks pass it.
4. Both colours share one database, and during the switch, the bake time and any rollback, each colour's version runs against that database. A breaking schema change would break whichever colour was not expecting it, so the schema must suit both versions (expand, then migrate code, then contract later).
5. Two causes: **long-lived connections** (streams, WebSockets) still attached to old NGINX workers and the old colour; **another layer** (CDN, browser cache, a second proxy, a DNS-based route) still serving old content or old routes. Tell them apart by sending new requests directly to the public address and comparing `X-Served-By` and `X-Version` headers (if those are new, the router is fine), by checking for old NGINX workers marked shutting down and open connections, and by requesting from outside the CDN or with caching disabled.
6. Three reasons: the old colour was **overwritten** by a later deploy (prevention: deploy only to the idle colour, record what each runs, keep it warm until the bake time ends); it was **stopped or scaled down** by a cost job or after the bake time (prevention: a defined warm period, and a rollback runbook that starts it first); it **crashes on start** because a contract migration changed the schema (prevention: keep contract migrations until the rollback window closes, and run the previous version's tests against the migrated schema). Also acceptable: a changed secret or configuration it still needs.
7. Keep the idle colour small for the smoke test and scale it up just before the switch; or run the idle colour only for the release window and tear it down after a short bake time; or use blue-green only in staging and a rolling or canary release in production. What you give up: a fully loaded test of the idle colour (scale-up becomes part of the risk), or the instant rollback after the warm period ends.
8. ```bash
   bad=0
   for _ in $(seq 1 20); do
     curl -fs http://127.0.0.1:8080/version | grep -q '"v2"' || bad=$((bad + 1))
   done
   [ "$bad" -eq 0 ] || { echo "$bad of 20 did not report v2"; exit 1; }
   ```
9. With blue-green you learn about the new version from **synthetic** traffic on the idle colour **before any customer is affected**, then everyone moves at once. With a canary you learn from **real** traffic, but a small share of customers is affected while you learn. Blue-green is better at catching obvious breakage safely; canary is better at catching problems only real traffic reveals.
