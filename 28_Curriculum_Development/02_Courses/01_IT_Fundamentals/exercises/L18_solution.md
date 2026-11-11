# C01-L18 Practical assignment: reference solution

Open only after you have a complete answer of your own. Your faults are random, so your note will differ; this example is for a round where `break.sh --reveal` printed `disk port`. Outputs are examples in the formats of Ubuntu 24.04.

## Part 1: incident note (example)

```text
Incident: brewbase-mini menu page down after maintenance (BB-2071)   Date: 2026-11-12   Author: <you>

Summary:      From 10:31 the Brewbase menu page did not load: browsers got "connection refused"
              (inside the VM) or "unable to connect" (host). Service restored 10:52.
Impact:       Menu page and ordering unavailable for about 21 minutes (lab: counter screens).
              No orders lost.

Timeline:
  10:31  Ticket received. Host browser http://127.0.0.1:8080/: "Unable to connect".
  10:32  VM: curl -i http://127.0.0.1:8080/ -> curl: (7) Couldn't connect to server.
  10:33  L1 network: hostname -I -> 10.0.2.15. Healthy.
  10:34  L2 OS: df -h /var/lib/brewbase-mini -> 14M 14M 0 100%. NOT healthy.
         sudo du -ah /var/lib/brewbase-mini | sort -h | tail -> 13M export-tmp/orders-export.tmp
  10:36  L3 process: systemctl status -> activating (auto-restart), status=1/FAILURE; enabled.
         journalctl -u brewbase-mini -n 10 -> "FATAL cannot write to /var/lib/brewbase-mini:
         No space left on device", repeating every 3 s.
  10:38  L4 port: brewbase.env -> BREWBASE_PORT=8081 (documented: 8080). NOT healthy.
  10:39  L5/L6: no answers possible yet; ls -l brewbase.db -> owner brewbase, 640. Healthy.
  10:41  CHANGE 1: sudo rm -rf /var/lib/brewbase-mini/export-tmp. df -> 1% used.
  10:42  Re-test: service active (running); curl :8080 still refused. ss -ltn -> 0.0.0.0:8081.
  10:44  CHANGE 2: BREWBASE_PORT=8080 in /etc/brewbase-mini/brewbase.env;
         sudo systemctl restart brewbase-mini.
  10:45  Re-test: ss -ltn -> 0.0.0.0:8080; curl /healthz -> 200; test order -> 201.
  10:47  Walked the checklist again from layer 1: all healthy. bash check.sh -> All checks passed.
  10:52  Host browser shows the menu (screenshot). Incident closed.

Cause 1 (layer 2, operating system): the service's data disk was 100% full because of a 13 MB
  temporary export file (export-tmp/orders-export.tmp). brewbase-mini checks it can write at
  start-up and exited with "No space left on device", so systemd restarted it every 3 s.
Cause 2 (layer 4, port): the settings file had been changed to BREWBASE_PORT=8081, so once the
  service could start it listened on 8081 instead of the documented and forwarded port 8080.
Fix:          1) deleted the leftover export file; 2) set BREWBASE_PORT=8080 and restarted.
Verification: check.sh all PASS; host browser shows the menu; a test order returned 201.
Prevention:   - The export job should write temporary files outside the data disk and delete them
                even when it fails; add an alert when /var/lib/brewbase-mini is above 80% used.
              - Settings changes go through review, and a post-change check compares the port the
                service listens on (ss -ltn) with the documented port before the window closes.
              - A monitor polls http://<server>:8080/healthz every minute, so we hear before customers.
```

Note how the second cause only became visible (10:42) after the first was fixed: the process layer was failing for a layer-2 reason, which hid the port change.

## Part 2: runbook (example)

```text
Runbook: brewbase-mini - menu page does not load               Ubuntu 24.04, service brewbase-mini

0. Reproduce as the user: load http://<host forwarding or VM IP>:8080/ ; in the VM:
   curl -i http://127.0.0.1:8080/   Write down the exact result and the time.
1. Network      hostname -I                     healthy: an address such as 10.0.2.15
                if empty: nmcli networking  -> if "disabled": nmcli networking on
                else check the VM's adapter in the hypervisor (connected, NAT).
2. OS           df -h / /var/lib/brewbase-mini  healthy: below 90% used; data disk mounted
                if full: sudo du -ah /var/lib/brewbase-mini | sort -h | tail ; remove only files
                you can explain (never brewbase.db). If not mounted: findmnt; sudo mount /var/lib/brewbase-mini
3. Process      systemctl status brewbase-mini --no-pager ; systemctl is-enabled brewbase-mini
                healthy: active (running), enabled
                if restart loop: journalctl -u brewbase-mini -n 30 --no-pager and read the FATAL line
                if inactive/disabled: sudo systemctl enable --now brewbase-mini
4. Port         ss -ltn | grep 808 ; cat /etc/brewbase-mini/brewbase.env
                healthy: 0.0.0.0:8080 and BREWBASE_PORT=8080, BREWBASE_HOST=0.0.0.0
                if different: fix the file, sudo systemctl restart brewbase-mini
5. Application  curl -i http://127.0.0.1:8080/healthz
                healthy: 200 {"status": "ok", "version": 2}; 503 lists the problems
6. Data         ls -l /var/lib/brewbase-mini/brewbase.db
                healthy: owner brewbase brewbase, -rw-r-----
                if not: sudo chown brewbase:brewbase <file> ; sudo chmod 640 <file>
7. Verify as the user: menu page from the host; test order:
   python3 /opt/brewbase-mini/brewbase_client.py order 1   -> HTTP 201
8. Walk steps 1-6 once more, then write the incident note.
```

## Marking notes

- Both causes must match `break.sh --reveal`, each on the right layer: `network` 1, `disk` 2, `stopped` 3, `port` 4, `db` 6. A cause recorded only as its symptom ("service was down") does not count for `disk` or `db`, whose real causes are on layers 2 and 6.
- The timeline must show at least one evidence entry before each change. A note whose first entry is a restart or a reinstall loses most of the marks for method, even if the service was restored.
- Accept prevention ideas that are specific and blameless; reject "be more careful" or naming individuals.
- Runbook: all six layers in order, real paths and service name, a "healthy looks like" for each step. Commands must work as written; deduct for ones that need editing to run.
- If the learner used `chmod 777` or ran the service as root to make it work, the note fails the "restore the intended state" expectation regardless of `check.sh` (which checks ownership but not every permission bit); give feedback on the security risk.
