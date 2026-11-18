# C15-LAB22 Break the cluster: default deny broke the coffee shop

> Lesson: C15-L22 NetworkPolicy and protecting Secrets · Tier: `local-k8s` · Cost: free · About 90 to 120 minutes · Status: draft · **Broken start**

## Objective

A teammate applied default-deny NetworkPolicies to the `brewbase` namespace and tightened the worker's RBAC role. Orders stop flowing. Find every missing flow and the RBAC denial, fix them with least privilege (keep default deny), prove an outsider is still blocked, and turn on Secret encryption at rest on the kind control plane.

## Environment and cost

Ubuntu 24.04 (VM, WSL2 or native) with Docker Engine and internet access. The scripts install `kind` and `kubectl` into `~/.local/bin` if missing and download the Calico v3.33.1 manifest from GitHub. Public images: `docker.io/library/busybox:1.36`, `docker.io/curlimages/curl:8.10.1`. No accounts, no paid services; the Secret holds a made-up value. About 2 GB RAM and 1 GB of downloads for a single-node cluster.

## Prerequisites

C15-L22 read (sections 4 and 7), C15-L20, C15-L21, C15-L10 (CNI).

## Tools and versions

kind v0.33.0, node image `kindest/node:v1.37.0` (digest in `files/lib.sh`), kubectl v1.37.0, Calico v3.33.1, Bash. **Status:** manifests parsed offline and scripts syntax-checked; **not run** against Docker or in CI. Two assumptions are untested: that Calico applies the worker's egress rule to the API server address after Service translation, and that the `sed` edit of the kind API server manifest matches the kubeadm layout.

## What you will build

```text
cluster c15-lab22 (Calico CNI), namespaces brewbase and monitoring
  brewbase: orders-api:8080, inventory-api:5000, queue:5672 (busybox httpd stand-ins), worker (curl loop), Secret db-credentials
  monitoring: scraper (curl loop scraping orders-api)
  policies: default-deny-all + allow-same-namespace-ingress (given); yours: DNS, worker egress, monitoring ingress
  RBAC: Role worker-config (given with a wrong resource name)
```

## Steps

1. **Break it.**

   ```bash
   bash setup.sh
   ```

   Expected: kind cluster, Calico ready, services running, then `Setup complete. ... Orders are failing.`

2. **Observe the symptoms.**

   ```bash
   kubectl -n brewbase logs deploy/worker --tail=5
   kubectl -n monitoring logs deploy/scraper --tail=3
   ```

   Lines show `config=000 inventory=000 queue=000` (curl status `000` means no HTTP answer: timeout or DNS failure) and `scrape=000`.

3. **Diagnose in layers.** From the worker's namespace: `kubectl -n brewbase exec deploy/worker -- nslookup inventory-api` (DNS), then `curl -m 3` to the IP and port of `inventory-api` and `queue`, then the API server. List the policies with `kubectl -n brewbase get networkpolicy` and read each one. Write down every missing flow before fixing anything.

4. **Fix DNS egress first** (all Pods, UDP and TCP 53 to `k8s-app=kube-dns` in `kube-system`), then re-test: names resolve but connections still time out.

5. **Fix the worker's egress**: to `inventory-api` on TCP 5000, to `queue` on TCP 5672, and to the API server. Get the API server address with `kubectl get endpointslices -l kubernetes.io/service-name=kubernetes` and allow only that `/32` on TCP 6443. Note that ingress from the same namespace is already allowed by the teammate's second policy.

6. **Fix the monitoring scrape**: ingress to `orders-api` on TCP 8080 from Pods labelled `app=scraper` in the namespace `monitoring`, in **one** `from` item (AND).

7. **Find the RBAC denial.** Once the API server is reachable the worker's `config=` becomes `403`. Run `kubectl auth can-i get configmaps/brewbase-config -n brewbase --as system:serviceaccount:brewbase:worker`, compare it with the Role's `resourceNames`, and fix that one rule.

8. **Enable encryption at rest** on the control plane following lesson section 7.3 (EncryptionConfiguration with `secretbox` first and `identity` last; add the flag, volume and mount to `/etc/kubernetes/manifests/kube-apiserver.yaml` after copying it somewhere outside the manifests folder; wait for the API server; rewrite all Secrets). Verify ciphertext in etcd.

9. **Check.**

   ```bash
   bash check.sh
   ```

   `check.sh` fails right after step 1 and passes when all of the above works. `bash solution.sh` applies the reference fix.

## Validation

`check.sh` requires: the worker's latest log line shows `config=200 inventory=200 queue=200`; the scraper's shows `scrape=200`; `default-deny-all` still exists and covers Ingress and Egress; a temporary Pod in the `default` namespace gets status `000` from `orders-api`; and etcd's value for `db-credentials` starts with `k8s:enc:secretbox:v1:key1`. It prints `PASS`/`FAIL` and exits non-zero on any failure (it retries for up to a minute to allow policies to take effect).

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Nodes stay `NotReady` after setup starts | Calico still starting | Wait; `kubectl -n kube-system get pods` |
| `config=000` after DNS and worker rules | Egress to the API server not allowed, or wrong IP | Re-read the `kubernetes` EndpointSlice address; allow port 6443 |
| `config=403` | RBAC `resourceNames` mismatch | Allow `get` on `brewbase-config` |
| API server does not return after the edit | YAML or path mistake in the manifest | `docker exec c15-lab22-control-plane cp /etc/kubernetes/kube-apiserver.yaml.bak /etc/kubernetes/manifests/kube-apiserver.yaml` |
| etcd value still readable | Secrets not rewritten | `kubectl get secrets -A -o json \| kubectl replace -f -` |
| Intruder pod check hangs | Image pull on first run | Wait; the check allows 3 minutes |

## Cleanup

```bash
bash cleanup.sh
```

Deletes the kind cluster, which also removes the encryption key.

## Stretch goals

- Replace `secretbox` with a second key and walk through the rotation steps in the lesson.
- Add a Calico or Cilium `GlobalNetworkPolicy`/`CiliumNetworkPolicy` that logs drops, and read them.
- Seal the `db-credentials` value with Sealed Secrets or encrypt it with SOPS and age, and show that the committed file is unreadable.
