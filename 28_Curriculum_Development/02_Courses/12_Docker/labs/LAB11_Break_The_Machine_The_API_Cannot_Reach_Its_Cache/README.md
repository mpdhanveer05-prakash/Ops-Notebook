# C12-LAB11 Break the machine: the API cannot reach its cache

> Lesson: [C12-L11 Container networking, port publishing and service discovery](../../lessons/L11_Container_Networking_Port_Publishing_And_Service_Discovery.md) · Tier: `local-containers` · Cost: free · About 45 to 60 minutes · Status: draft, not yet run with Docker · Broken start: yes

## Objective

A script starts the Brewbase `orders-api` (a small stand-in) and its Valkey cache with three faults. Find them using `docker inspect`, `docker network inspect`, name resolution and `nicolaka/netshoot`, restore `/readyz` to HTTP 200, and then republish the API port so that only the machine itself can reach it.

## Environment and cost

Ubuntu Server 24.04 (VM, WSL2 or native) with Docker Engine. Public images only: `python:3.12-slim`, `valkey/valkey:8`, and `nicolaka/netshoot` (pulled during the lab). No accounts, no cost. The stand-in `api.py` is a teaching script, not the real Brewbase code.

## Prerequisites

C12-L11 sections 1 to 8, C12-L06 (reading `docker logs` and `docker inspect`) and C04-L09 (NAT and port forwarding).

## Tools and versions

`docker version` (record it), `curl`, `ip`. Note: Docker Desktop and WSL2 setups publish ports differently from native Linux; the last check may report `SKIP` there.

## What you will build

```text
start (faulty)                              goal
 default bridge        c12l11-back           c12l11-back (one user-defined network)
 [c12l11-api] --X--    [c12l11-cache]        [c12l11-api] --name "cache"--> [c12l11-cache]
 published on all interfaces                 published on 127.0.0.1:18080 only
```

## Steps

1. Start the broken system.
   ```bash
   bash setup.sh
   curl -i http://127.0.0.1:18080/healthz
   curl -i http://127.0.0.1:18080/readyz
   ```
   Expected: `/healthz` returns 200 (the process is alive), `/readyz` returns 503 with a JSON body that names what failed.
2. Read the evidence before changing anything.
   ```bash
   docker logs c12l11-api
   docker inspect -f '{{json .NetworkSettings.Networks}}' c12l11-api
   docker inspect -f '{{json .NetworkSettings.Networks}}' c12l11-cache
   docker network inspect c12l11-back
   ```
3. Write down in `~/c12-lab11/notes.md`, in your own words, the three faults, the evidence for each, and the order in which you fixed them. A fault can hide behind another one: fix one, re-test `/readyz`, read the new message.
4. Use a debugging container that shares the API's network namespace.
   ```bash
   docker run --rm -it --network container:c12l11-api nicolaka/netshoot
   # inside: getent hosts cache ; dig cache ; ss -tlnp ; nc -zv <ip> 6379
   ```
5. Fix the connectivity until `curl -i http://127.0.0.1:18080/readyz` returns 200. You may use `docker network connect` (including `--alias`), `docker network disconnect`, or remove and re-run containers. Keep the container names `c12l11-api` and `c12l11-cache`, the network `c12l11-back` and the host port 18080.
6. The API is currently published with `-p 18080:3000`, which listens on every host interface. Recreate it so that the port is published as `127.0.0.1:18080:3000`. Confirm with `docker port c12l11-api` and `sudo nft list ruleset | grep 18080` (or `sudo iptables -t nat -S DOCKER`): the DNAT rule should now match only the loopback address.
7. Optional: write one paragraph on why a firewall such as ufw would not have protected the first, unrestricted publication.

## Validation

```bash
bash check.sh
```

Checks: `/readyz` returns 200; the container's published port is bound to `127.0.0.1` only; and, when the machine has a non-loopback address, the API does **not** answer on that address (otherwise `SKIP`). After `setup.sh` the checker must fail; after `solution.sh` it must pass.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `docker: Error response ... port is already allocated` | Something else uses 18080 | Stop it, or run `docker ps` to find an old lab container |
| `/readyz` says `Name or service not known` | The name `cache` does not resolve from where the API is | Which networks is the API on? Does the cache have an alias or name `cache` on that network? |
| `/readyz` says `Connection refused` after names work | The server is up but not listening on the container's network interface | `ss -tlnp` inside the cache container's namespace; check the `valkey-server` command line |
| `network ... has active endpoints` on removal | Containers still attached | Remove or disconnect them first |
| The external-address check says `SKIP` | No non-loopback IPv4 address detected (some WSL2 and Desktop setups) | Test from a second machine, or from another container with `curl http://<host-ip>:18080` |

## Cleanup

```bash
bash cleanup.sh
```

## Stretch goals

- Repair faults 1 and 2 without removing any container (use `docker network connect`, `disconnect` and `--alias`). Explain why fault 3 and the port publication each need a new container.
- Repeat the exercise with `docker compose` instead of `docker run` and note which faults cannot occur there by default.
- Run `docker run --rm --network none alpine ip addr` and explain what you see.
