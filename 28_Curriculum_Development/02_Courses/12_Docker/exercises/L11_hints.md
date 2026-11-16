# C12-L11 Break the machine: the API cannot reach its cache: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: where to start</summary>

Do not change anything yet. `curl -i http://127.0.0.1:18080/readyz` returns a JSON body with the reason. Then read `docker logs c12l11-api`. The message tells you which of the three questions (name, route, listener) is answered "no" first.
</details>

<details>
<summary>Hint 2: the network membership</summary>

`docker inspect -f '{{json .NetworkSettings.Networks}}' c12l11-api` and the same for `c12l11-cache`. Compare the network names. A container can only resolve and reach containers on a network it is also attached to. `docker network connect <network> <container>` attaches a running container.
</details>

<details>
<summary>Hint 3: the name</summary>

The API asks for the host name `cache`. Run `docker run --rm -it --network container:c12l11-api nicolaka/netshoot` and try `getent hosts cache` and `getent hosts c12l11-cache`. If only the second one works, the name the application uses is not a name of the container. An alias solves this, but an alias is set when a container is attached to a network.
</details>

<details>
<summary>Hint 4: the listener</summary>

When the name and the route work and you still get "connection refused", the server is not listening on the interface the traffic arrives on. Check inside the cache container's namespace: `docker run --rm --network container:c12l11-cache nicolaka/netshoot ss -ltn`. Which local address does port 6379 show? Then read the command line the cache was started with (`docker inspect -f '{{.Config.Cmd}}' c12l11-cache`). A listen address is set when a process starts, so this fault needs a new container; keep the name, network and alias when you recreate it.
</details>

<details>
<summary>Hint 5: republishing on localhost only</summary>

Published ports cannot be edited. Remove `c12l11-api` and run it again, on `c12l11-back`, with `-p 127.0.0.1:18080:3000` (host address first, then host port, then container port), the same `CACHE_HOST=cache` variable and the same read-only mount of `api.py`. Confirm with `docker port c12l11-api`.
</details>

<details>
<summary>Hint 6: proving it is not reachable from outside</summary>

Find the host's own address with `ip -4 route get 1.1.1.1` (the `src` value) and run `curl -m 3 http://<that address>:18080/healthz`. It must fail, while the same request to `127.0.0.1` succeeds. Then look at the NAT rule: `sudo iptables -t nat -S DOCKER | grep 18080` (or `sudo nft list ruleset | grep 18080`). Compare it with the rule for an unrestricted publish.
</details>

<details>
<summary>Hint 7: the firewall paragraph</summary>

Three sentences are enough: what Docker writes (DNAT and forwarding rules), where those rules are evaluated relative to `ufw` (before it, for forwarded traffic), and what you did about it (bind to loopback; mention `DOCKER-USER` as the supported place for extra restrictions).
</details>
