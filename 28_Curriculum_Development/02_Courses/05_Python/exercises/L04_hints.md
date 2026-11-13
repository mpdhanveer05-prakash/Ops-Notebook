# C05-L04 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: one pass, two lookup tables</summary>

Loop over `DEPLOYMENTS` once with `for host, service, port in DEPLOYMENTS:`. Build `by_host = defaultdict(list)` (host to services) and `by_endpoint = defaultdict(list)` whose key is the tuple `(host, port)`. A tuple works as a key because it is hashable. Every later question reads these two tables; none needs another loop over the raw data.
</details>

<details><summary>Hint 2: printing in order</summary>

`for host in sorted(by_host):` gives the hosts alphabetically; `", ".join(sorted(by_host[host]))` gives the sorted services. Remember that `sorted` returns a new list and never changes the dictionary.
</details>

<details><summary>Hint 3: conflicts and missing agents</summary>

A conflict is an endpoint whose list has more than one service: `{key: svcs for key, svcs in by_endpoint.items() if len(svcs) > 1}`. Hosts without the agent: `[h for h, svcs in by_host.items() if "node-exporter" not in svcs]`, then `sorted(...)`. Print `none` when a list is empty (`", ".join(x) or "none"`: an empty string is falsy, so `or` supplies the fallback).
</details>

<details><summary>Hint 4: stateful hosts that are not backed up</summary>

Build a set of hosts that run a stateful service with a set comprehension, `{host for host, service, _ in DEPLOYMENTS if service in STATEFUL}`, and subtract `BACKED_UP`. `_` is the conventional name for a value you ignore.
</details>

<details><summary>Hint 5: the top three</summary>

`Counter(service for _, service, _ in DEPLOYMENTS)` counts, but ties in `most_common` follow input order. Sort the items yourself with `key=lambda kv: (-kv[1], kv[0])` and slice `[:3]`. (Using `_` twice in one unpacking is legal.)
</details>
