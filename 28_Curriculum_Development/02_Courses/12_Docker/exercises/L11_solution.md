# C12-L11 Break the machine: the API cannot reach its cache: reference solution and marking notes

`labs/LAB11_Break_The_Machine_The_API_Cannot_Reach_Its_Cache/solution.sh` applies this repair. The scripts were not run against Docker during authoring; verify the commands on your machine.

## The three faults and the evidence

| # | Fault | Evidence | Why it breaks the request |
|---|---|---|---|
| 1 | API on the default `bridge`, cache on `c12l11-back` | `docker inspect -f '{{json .NetworkSettings.Networks}}'` shows `bridge` for the API and `c12l11-back` for the cache | The API has no embedded DNS and no path to the cache's network: the name does not resolve |
| 2 | API asks for `cache`, the container is only `c12l11-cache` | After attaching the API to `c12l11-back`, `/readyz` still says the name is not known; `getent hosts c12l11-cache` works in netshoot, `getent hosts cache` does not | Names and aliases are the only things the embedded DNS answers for; `cache` is neither |
| 3 | Valkey started with `--bind 127.0.0.1` | The name now resolves, `/readyz` reports `Connection refused`; `ss -ltn` in the cache's namespace shows `127.0.0.1:6379` | The server only accepts connections arriving on its own loopback |

Because each fault hides the next, the order of discovery is 1, 2, 3 (the order in the table).

## Reference repair

Faults 1 and 2 can be repaired in place, fault 3 needs a new cache container, and the port publication needs a new API container:

```bash
docker network connect c12l11-back c12l11-api                         # fault 1
docker network disconnect c12l11-back c12l11-cache                    # fault 2: re-attach with an alias
docker network connect --alias cache c12l11-back c12l11-cache
docker rm -f c12l11-cache                                             # fault 3: listen on all interfaces
docker run -d --name c12l11-cache --network c12l11-back --network-alias cache \
  valkey/valkey:8 valkey-server --bind 0.0.0.0
docker rm -f c12l11-api                                               # restrict the published port
docker run -d --name c12l11-api --network c12l11-back -e CACHE_HOST=cache -p 127.0.0.1:18080:3000 \
  -v "$HOME/c12-lab11/api.py:/app/api.py:ro" python:3.12-slim python -u /app/api.py
```

`solution.sh` takes the shorter route of recreating both containers directly in their final form. Either is acceptable; marking cares about the end state and the evidence.

Note on `--bind 0.0.0.0`: this lab binds to every address **inside the cache container**. That is safe here because nothing is published for the cache and it sits on a private network; it is not an invitation to publish the port.

## Marking notes

| Criterion | Evidence | Marks |
|---|---|---|
| `/readyz` returns 200 with `cache: PONG` | `check.sh` PASS line | 2 |
| Cache and API share `c12l11-back`; `cache` resolves | netshoot `getent hosts cache` output | 2 |
| Published port only on `127.0.0.1` and the NAT rule shows the loopback address | `docker port` output, rule line in the notes | 2 |
| Notes name all three faults with a command and an output line for each, and the order of repair | `notes.md` | 3 |
| Firewall paragraph states the mechanism and one mitigation | `notes.md` | 1 |

Full marks require all five criteria. Common deductions: repairing by `--network host` (removes the isolation the lab is about), recreating everything with `docker run --network host`, a repair that publishes the cache port to make the API work, notes that describe the fix but not the evidence.

## Model firewall paragraph

Docker implements a published port with NAT and forwarding rules that it writes itself. For forwarded traffic those rules are matched and accepted before the rules managed by `ufw`, so a "deny incoming" policy in `ufw` does not stop connections to a published container port. The original `-p 18080:3000` therefore exposed the API to every machine that could reach the VM. Publishing on `127.0.0.1` makes the DNAT rule match only the loopback address, and `DOCKER-USER` is the chain Docker leaves for additional restrictions when a port must be published to a limited audience.
