# C15-LAB10: Swap the CNI and follow a packet

## Objective

Build a pod network from nothing: create a kind cluster with the default CNI disabled, see that nodes stay `NotReady`, install Cilium, and follow one request between two pods on different nodes with `tcpdump` on the nodes and Hubble. Produce `packet-path.md`: the annotated path with every hop identified.

## Environment and cost

Free. Linux (Ubuntu 24.04 recommended) with Docker Engine, internet access, about 6 GB free RAM and 10 GB disk. The scripts download pinned `kind`, `kubectl` and `helm` into `~/.local/bin` if they are not installed. Expected time: 60-75 minutes.

## Prerequisites

C15-L10 and C15-L09. You should know what a veth pair, a route and a network namespace are.

## Tools and versions

kind v0.33.0 with node image `kindest/node:v1.37.0` (digest pinned in `files/lib.sh`), kubectl v1.37.2, Helm v4.3.2, Cilium Helm chart 1.20.4 (chart versions are pinned; override with `CILIUM_VERSION`), `hashicorp/http-echo:1.0`, `curlimages/curl:8.11.1`.

> Authoring note: the scripts were written on a machine without Docker and have **not** been run end to end. They passed `bash -n` and the YAML files parse. If a step differs on your machine, trust the error message and tell the maintainers.

## What you will build

```text
   worker (client pod) --veth--> cilium (eBPF) --cilium_vxlan--> UDP 8472 --> worker2 --> veth --> server pod
   control-plane (no pods of ours)
```

## Steps

Run the scripts from this folder. `setup.sh` starts the exercise; the steps below are what you do next (or run `./solution.sh` to see the reference run).

1. **Start the lab.**
   ```bash
   chmod +x *.sh && ./setup.sh
   ```
   Expected: three nodes, all `NotReady`. Why: nothing has written a CNI configuration to `/etc/cni/net.d`.
2. **Confirm the diagnosis.**
   ```bash
   kubectl --context kind-c15-lab10 describe node c15-lab10-worker | grep -i -A3 "Ready "
   kubectl --context kind-c15-lab10 -n kube-system get pods
   docker exec c15-lab10-worker ls /etc/cni/net.d
   ```
   Expected: a message about the CNI not being initialised; CoreDNS `Pending`; an empty directory.
3. **Install Cilium** with the Helm command from the lesson (section 7.2), `--kube-context kind-c15-lab10`, and wait for `daemonset/cilium`. Expected: nodes `Ready`, `cilium_vxlan` on each node.
4. **Start the two pods:** `kubectl --context kind-c15-lab10 apply -f pods.yaml` (copied to `~/c15-lab10/pods.yaml`), then note both pod IPs and both node IPs.
5. **Capture** on `c15-lab10-worker`: first `eth0` with `udp port 8472` (underlay), then `cilium_vxlan` with `tcp port 8080` (unwrapped); send a request from the client in the meantime. Install `tcpdump` inside the node containers first (lesson 7.4).
6. **Observe in Hubble:** `hubble observe --from-pod default/client` inside the Cilium agent pod on the client's node.
7. **Find the veth:** the pod's `eth0` `iflink` is the interface index of its host end; look it up with `ip -o link` on the node.
8. **Test policy:** apply `deny.yaml`, confirm the request times out, delete it, confirm the request works.
9. **Write `~/c15-lab10/packet-path.md`** as described in the lesson's assignment.

## Validation

```bash
./check.sh
```

Checks (each prints `PASS` or `FAIL`): three nodes Ready; Cilium DaemonSet ready; kindnet absent; `cilium_vxlan` exists; client and server on different nodes; cross-node request succeeds; a deny policy blocks traffic and removing it restores traffic; `packet-path.md` contains both pod IPs, both node IPs and `cilium_vxlan`. The check applies and removes the deny policy itself.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `kind create cluster` fails with a port or name error | A cluster named `c15-lab10` exists | `./cleanup.sh`, then `./setup.sh` |
| `kubectl wait` on nodes times out | Cilium pods cannot pull images or are crash-looping | `kubectl --context kind-c15-lab10 -n kube-system get pods`, then `describe` and `logs` |
| `apt-get` fails inside the node | No internet from the node container | Check Docker DNS and proxy settings; retry |
| `hubble observe` prints nothing | Request was sent before the command ran, or wrong pod name | Run the request again immediately after starting `hubble observe --follow` |
| `Too many open files` in Cilium logs on a busy host | Low inotify limits | `sudo sysctl fs.inotify.max_user_instances=512 fs.inotify.max_user_watches=524288` |

## Cleanup

```bash
./cleanup.sh && ./check.sh --cleaned
```

Deletes the kind cluster and `~/c15-lab10`. Downloaded tools in `~/.local/bin` stay.

## Stretch goals

1. Recreate the cluster with Calico instead of Cilium and compare the interface names and routes on a node.
2. Install Cilium with `routingMode=native` and `autoDirectNodeRoutes=true` (kind nodes share a Docker network, so direct routes work) and show that `tcpdump` on `eth0` now shows the real pod IPs with no UDP 8472.
3. Lower the pod MTU and use `ping -M do -s` between pods to find the largest payload that passes.
