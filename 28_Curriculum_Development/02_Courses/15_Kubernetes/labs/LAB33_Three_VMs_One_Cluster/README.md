# C15-LAB33: Three VMs, one cluster

## Objective

Build a three-node Kubernetes 1.36 cluster with kubeadm on Ubuntu Server 24.04 VMs: prepare nodes, install containerd 2.x and the Kubernetes packages from pkgs.k8s.io, bootstrap with a configuration file, join two workers, install a CNI and pass smoke tests. Document every version you used.

## Environment and cost

Free, on your own machine. Three Ubuntu Server 24.04 LTS VMs (Multipass, VirtualBox or Hyper-V): `cp1` 2 vCPU / 2-4 GB, `worker1` and `worker2` 2 vCPU / 2 GB each, 20 GB disks, all on one network where they can reach each other and the internet (for example a bridged or NAT-plus-host-only network). With 8 GB of host RAM use `cp1` and one worker and skip the two-worker criterion. Time: 2.5 to 3.5 hours. **Automation: partial** (hypervisor steps are manual; see `lab.yaml`).

## Prerequisites

Lesson C15-L33 sections 4 and 5; SSH access to the VMs; the VM IP addresses written down.

## Tools and versions

Ubuntu Server 24.04 LTS; containerd 2.x (`containerd.io` from Docker's apt repo); kubeadm, kubelet, kubectl 1.36.x from `pkgs.k8s.io` (the files use 1.36.5, the latest 1.36 patch listed on kubernetes.io/releases when this lab was written; check and adjust); a CNI of your choice. **Look up the current Calico or Cilium release on the project's documentation and record it.**

## What you will build

```text
cp1 (192.168.56.11)  control plane, static Pods, etcd
worker1, worker2     kubelet + containerd + kube-proxy (nftables) + CNI agent
Pod CIDR 10.244.0.0/16, Service CIDR 10.96.0.0/12
```

## Steps

1. **Create the VMs** with unique hostnames (`cp1`, `worker1`, `worker2`). If you cloned one VM, regenerate machine IDs and confirm `sudo cat /sys/class/dmi/id/product_uuid` differs. Note each VM's IP.
2. **Copy the lab files** to every VM (`scp -r files user@vm:`).
3. **Prepare each node:** `K8S_MINOR=1.36 ./files/prep-node.sh`. Read its output: identity, cgroup, swap, versions. Then check `kubeadm config images list | grep pause` and compare with the sandbox image in `/etc/containerd/config.toml`; set `sandbox` under the pinned-images section to match if they differ, and restart containerd.
4. **Write `VERSIONS.md`** with the output of the version commands from each node.
5. **Edit `files/kubeadm-init.yaml`** on `cp1` (IP, `kubernetesVersion`, endpoint), then rehearse: `sudo kubeadm init --config files/kubeadm-init.yaml --dry-run`.
6. **Initialise:** `sudo kubeadm init --config files/kubeadm-init.yaml | tee kubeadm-init.out`. Configure kubectl as the output explains. Expected: "Your Kubernetes control-plane has initialized successfully". `kubectl get nodes` shows `cp1 NotReady`.
7. **Inspect:** `sudo ls /etc/kubernetes/manifests /etc/kubernetes/pki`, `sudo crictl ps`, `sudo kubeadm certs check-expiration`.
8. **Install the CNI** following its documentation for your version, with Pod CIDR `10.244.0.0/16`. Watch `kubectl get pods -n kube-system -w` until CoreDNS and the CNI are Running and `cp1` is Ready.
9. **Join the workers:** on `cp1` run `kubeadm token create --print-join-command`; compute the CA hash yourself and compare. On each worker run the join command (or fill `files/kubeadm-join.yaml` and use `--config`). Expected: `kubectl get nodes -o wide` shows three Ready nodes.
10. **Smoke tests:** `./check.sh` on `cp1`. Investigate any FAIL before continuing.
11. **Break and repair (optional):** run `files/reset-node.sh` on `worker2`, create a new token, and rejoin using only your files.

## Validation

`./check.sh` verifies at least three nodes are Ready and runs: cross-node Pod traffic, cluster DNS, a ClusterIP Service, and a PVC bound to a static hostPath PV with a writing Pod. Evidence to submit: `kubectl get nodes -o wide`, the check output and `VERSIONS.md`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `kubeadm init` hangs at "waiting for the kubelet to boot the control plane" | cgroup driver mismatch, sandbox image mismatch, containerd down | `journalctl -u kubelet -e`; `sudo crictl ps -a`; confirm `SystemdCgroup = true` |
| Node stays NotReady | No CNI, or Pod CIDR mismatch | `kubectl -n kube-system get pods`; check CNI logs |
| `join` fails: token invalid | Expired | Create a new token |
| `join` fails: x509 / identity | Wrong discovery hash | Recompute from `/etc/kubernetes/pki/ca.crt` |
| Cross-node test fails | Firewall or MTU on the VM network | Allow UDP 8472/4789 (VXLAN) or the CNI's ports; test with `ping -M do -s 1400` |
| Memory pressure on 8 GB hosts | Three VMs plus a desktop | Run `cp1` plus one worker |

## Cleanup

Delete the VMs, or run `files/reset-node.sh` on each to return to a pre-kubeadm state (L34 and L35 reuse this cluster, so keep it if you will continue).

## Stretch goals

1. Re-run the build with a `ClusterConfiguration` for an HA endpoint (a second VM running HAProxy) and add a second control-plane node with `--control-plane --certificate-key`.
2. Switch kube-proxy between iptables and nftables and compare the generated rules (`nft list ruleset`).
3. Script the whole build with cloud-init or Ansible.
