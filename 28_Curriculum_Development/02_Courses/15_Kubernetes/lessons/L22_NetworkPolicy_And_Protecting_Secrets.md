---
id: C15-L22
course: C15
module: C15-M6
title: NetworkPolicy and protecting Secrets
level: advanced
type: hands-on
estimated_minutes: 150
prerequisites: [C15-L21, C15-L10]
environment: local-k8s
cost: "Free. kind on Docker Engine with Calico; public images only; no accounts."
tools: ["kind v0.33.0 with node image kindest/node v1.37.0", "Calico v3.33.1 (CNI that enforces NetworkPolicy)", "kubectl v1.37.x", "Bash on Ubuntu 24.04"]
diagrams: [C15-D16]
labs: [C15-LAB22]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# NetworkPolicy and protecting Secrets

## 1. Lesson introduction

By default, every Pod in a Kubernetes cluster can open a connection to every other Pod, in every namespace. The `worker` can reach `postgres`, and so can an experimental Pod somebody started in a scratch namespace last week, and so can a compromised container in any workload. The network is flat and open. That is convenient for getting started and dangerous for everything after.

A **NetworkPolicy** is how you close that network down: you declare which Pods may talk to which, and the CNI plugin (C15-L10) enforces it. The standard pattern is **default deny** followed by a short list of explicit allows. It is simple in principle and full of traps in practice: DNS stops working, health checks and monitoring break, policies that look right do nothing because the CNI does not enforce them, and the failures look like application bugs.

The second half of this lesson is about **Secrets**. Kubernetes Secrets are base64-encoded, not encrypted, and by default they sit in etcd as plain text. You will learn how to turn on **encryption at rest** and what KMS providers add, and how teams keep secrets out of Git using **Sealed Secrets**, **SOPS** or the **External Secrets Operator**. Finally you will practise reading two failure signatures that follow from tightening a cluster: connections that time out (network policy) and `403 Forbidden` from the API (RBAC).

**The problem this lesson solves:** an open network and plain-text Secrets turn any single compromised Pod into access to everything. Policies and encryption limit the blast radius, but only if you can also recognise and repair the failures they cause.

## 2. Prerequisites

- C15-L21 and C15-L20: RBAC and Pod-level hardening; `403 Forbidden` reading.
- C15-L10: the Pod network and CNI plugins; you know that the CNI assigns Pod IPs and that different CNIs have different features.
- C04: TCP/UDP ports, DNS, and the idea of a stateful firewall; C15-L09 for Services and cluster DNS.

**Self-check:**

1. A Pod calls `inventory-api:5000`. Which two kinds of traffic does that cause? (A DNS lookup to CoreDNS, then a TCP connection to a Pod IP behind the Service.)
2. What object stores Secret data, and how is it encoded in the API? (etcd, as base64 in the object; base64 is an encoding, not encryption.)
3. Which component assigns Pod IPs and sets up Pod networking? (The CNI plugin.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Implement default-deny ingress and egress NetworkPolicies and open only the flows an application needs, including DNS.
2. Explain how policy selection, `namespaceSelector` and `ipBlock` combine and why enforcement depends on the CNI.
3. Configure encryption at rest for Secrets and explain KMS v2 providers.
4. Compare Sealed Secrets, SOPS and External Secrets Operator for keeping secrets out of Git.
5. Diagnose application failures caused by missing policy rules or RBAC denials.

## 4. Conceptual explanation

### 4.1 The NetworkPolicy model: isolation plus additive allows

Three rules explain almost everything:

1. **Pods are non-isolated until selected.** A Pod that no policy selects accepts and sends all traffic.
2. **Selection isolates, per direction.** As soon as at least one NetworkPolicy selects a Pod with `Ingress` in its `policyTypes`, that Pod accepts **only** the ingress traffic that some selecting policy allows. The same holds for `Egress`. Directions are independent: a Pod isolated for ingress may still send anywhere.
3. **Policies only add allows.** There is no deny rule and no priority. The permitted traffic for a Pod is the **union** of the allow rules of every policy that selects it. Two policies cannot conflict; more policies can only open more.

NetworkPolicies are also **stateful**: if a connection is allowed in one direction, the reply packets of that connection are allowed back without a rule. And they act on **Pod IP traffic**, so you write rules in terms of Pods, namespaces and IP blocks, not Service names; the Service IP is translated to a Pod IP before the policy applies on mainstream CNIs.

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-all
  namespace: brewbase
spec:
  podSelector: {}          # empty selector: every Pod in this namespace
  policyTypes: ["Ingress", "Egress"]
```

With no `ingress` or `egress` section, this selects every Pod in `brewbase`, isolates them in both directions and allows nothing. That is the standard first policy. Everything the application needs is then opened by further small policies.

### 4.2 Selecting the other end: three selectors and one big trap

A rule's `from` (ingress) or `to` (egress) list describes the allowed peers with three kinds of selector:

| Selector | Matches |
|---|---|
| `podSelector` | Pods with given labels **in the policy's own namespace** (or in the namespaces chosen alongside it) |
| `namespaceSelector` | All Pods in namespaces whose labels match. Every namespace carries the automatic label `kubernetes.io/metadata.name: <name>`, which is the reliable way to select one by name |
| `ipBlock` | A CIDR range, with optional `except` entries; for traffic to or from things that are not Pods (external services, node IPs) |

Now the trap. Within one list item, selectors combine with **AND**; separate list items combine with **OR**:

```yaml
# AND: Pods labelled app=prometheus that live in namespace monitoring
ingress:
  - from:
      - namespaceSelector:
          matchLabels: {kubernetes.io/metadata.name: monitoring}
        podSelector:
          matchLabels: {app: prometheus}
```

```yaml
# OR: every Pod in namespace monitoring, PLUS Pods labelled app=prometheus in this namespace
ingress:
  - from:
      - namespaceSelector:
          matchLabels: {kubernetes.io/metadata.name: monitoring}
      - podSelector:
          matchLabels: {app: prometheus}
```

The only difference is a hyphen. The second form is wider than most authors intend. When you review a policy, count the dashes.

`ports` in a rule restricts protocol and port (`protocol: TCP`, `port: 5000`, optionally an `endPort` range and named ports). A rule with `from` and no `ports` allows any port from those peers; a rule with `ports` and no `to` or `from` allows those ports to or from anywhere.

### 4.3 DNS: the egress rule everybody forgets

Under default deny for egress, a Pod cannot even look up `inventory-api`, because the lookup is traffic to CoreDNS in `kube-system`. The application then fails with "name resolution" errors that look nothing like a network policy problem. Add an egress rule that allows DNS:

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-dns-egress
  namespace: brewbase
spec:
  podSelector: {}
  policyTypes: ["Egress"]
  egress:
    - to:
        - namespaceSelector:
            matchLabels: {kubernetes.io/metadata.name: kube-system}
          podSelector:
            matchLabels: {k8s-app: kube-dns}
      ports:
        - {protocol: UDP, port: 53}
        - {protocol: TCP, port: 53}
```

DNS uses UDP 53 and falls back to TCP 53 for large answers, so allow both. CoreDNS Pods are labelled `k8s-app: kube-dns` even though the Deployment is named `coredns`. If the cluster uses a node-local DNS cache, the allowed destination is different; check where `/etc/resolv.conf` points inside a Pod.

### 4.4 The CNI decides whether policies are enforced

The API server stores any valid NetworkPolicy object. **Enforcement is done by the network plugin.** A CNI that does not implement NetworkPolicy accepts the objects and ignores them: no error, no warning, no effect. That is a dangerous false sense of security.

- **Calico** and **Cilium** enforce NetworkPolicy and add their own, richer resources (Calico `GlobalNetworkPolicy`; Cilium `CiliumNetworkPolicy` with layer-7 and DNS-name rules, and **Hubble** for flow visibility).
- **Flannel** by itself does not enforce policy. kind's default CNI has historically not been relied on for enforcement, so this course installs **Calico** on kind for policy labs. Whatever you use, **test that a deny really denies**.
- **AdminNetworkPolicy and BaselineAdminNetworkPolicy** (`policy.networking.k8s.io`, a SIG Network API) let cluster administrators set cluster-wide rules that namespace owners cannot override. Support and maturity depend on the CNI and the API version, so treat it as an overview topic and read your CNI's documentation before depending on it.

### 4.5 Testing a policy

Never trust a policy you have not tried to break. Use a Pod with network tools, such as the public `nicolaka/netshoot` image, in the namespace or label set you want to test from:

```bash
kubectl run probe -n default --rm -it --restart=Never --image=docker.io/nicolaka/netshoot -- \
  curl -sS -m 3 http://orders-api.brewbase.svc:8080/
```

`-m 3` makes curl give up after 3 seconds: a **timeout** is the signature of a policy that silently drops packets, while "connection refused" means the packet arrived and nothing listens. With Cilium, `hubble observe --verdict DROPPED` shows dropped flows with the policy that dropped them, which turns guesswork into reading.

### 4.6 Secrets are not secret by default

A Kubernetes **Secret** stores small sensitive values (passwords, tokens, keys). Three facts to hold together:

- The data is **base64-encoded**, which anyone can reverse with `base64 -d`. Base64 is a way to carry binary data in YAML, not a protection.
- By default the API server writes the Secret to **etcd in plain text**. Anyone who can read etcd, or a backup of it (C15-L35), reads every Secret.
- **RBAC is the first line of defence**: restrict `get`, `list` and `watch` on Secrets (C15-L20), restrict `create` on Pods (a Pod can mount any Secret in its namespace) and remember `pods/exec`.

### 4.7 Encryption at rest

The API server can encrypt chosen resources before writing them to etcd. You describe this in an **EncryptionConfiguration** file and pass it to the kube-apiserver with `--encryption-provider-config`:

```yaml
apiVersion: apiserver.config.k8s.io/v1
kind: EncryptionConfiguration
resources:
  - resources: ["secrets"]
    providers:
      - secretbox:
          keys:
            - name: key1
              secret: <base64 of 32 random bytes>
      - identity: {}
```

The **provider list is ordered**: the **first** provider encrypts every new write; on reads the API server tries each provider that matches the stored prefix. `identity: {}` means "no encryption" and, placed last, lets the server still read objects that were stored before encryption was on. Placed first, it turns encryption off for new writes. The stored value begins with a prefix such as `k8s:enc:secretbox:v1:key1:`, which tells the server how to decrypt it.

| Provider | Notes |
|---|---|
| `identity` | No encryption (the default) |
| `aescbc` | AES-CBC with a local key; works but has known weaknesses and is not the recommended choice |
| `aesgcm` | AES-GCM with a local key; requires careful key rotation because of nonce reuse limits; discouraged for most uses |
| `secretbox` | XSalsa20-Poly1305 with a local key; a good choice when you manage the key file yourself |
| `kms` (v2) | **Envelope encryption**: the API server generates data-encryption keys (DEKs), and an external **Key Management Service** (a cloud KMS, HSM or Vault, reached through a small plugin on a local socket) holds the key-encryption key (KEK). **KMS v2 is stable since v1.29**; KMS v1 is deprecated and disabled by default |

Local-key providers have an inherent weakness: the key file lives on the same control-plane node as the encrypted data, so someone with access to the node has both. KMS keeps the KEK outside the cluster, which is why managed Kubernetes services implement their "envelope encryption" option with their cloud's KMS. In KMS v2 each stored object gets its own DEK, and the DEK seed rotates when you rotate the KEK.

**Rotation** is a four-step dance, because the server must be able to read old data at every moment: (1) add the new key **second** in the list and restart all API servers so every server can decrypt with it; (2) move the new key to **first** and restart again so new writes use it; (3) **re-encrypt existing data** by rewriting it, for example `kubectl get secrets -A -o json | kubectl replace -f -`; (4) remove the old key and restart. Enabling encryption for the first time is the same procedure with `identity` as the "old" provider. Remember that **etcd backups taken before step 3 still contain old ciphertext or plaintext**.

You verify encryption by reading the raw value from etcd: the stored bytes start with the prefix, not with readable text. The lab does exactly this on the kind control plane.

### 4.8 Keeping secrets out of Git

GitOps (C15-L29, C15-L30) means the cluster's desired state lives in Git, but a plain Secret manifest in Git is a leak that lives forever in history. Three common solutions:

| Approach | How it works | Strengths | Trade-offs |
|---|---|---|---|
| **Sealed Secrets** (Bitnami) | A controller in the cluster holds a private key; you encrypt a Secret with the public key using `kubeseal`, producing a `SealedSecret` that is safe to commit; the controller decrypts it into a normal Secret | Simple, no external system, works with plain GitOps | A sealed secret is bound to one cluster's key (back the key up); rotation means re-sealing; the controller key is a crown jewel |
| **SOPS with age** (CNCF) | Encrypts the *values* inside YAML files in Git with an `age` key (or a cloud KMS key); the diff stays readable because keys stay in clear; Flux and Argo CD can decrypt at deploy time | Great for any file, works in CI, no controller of its own | The decryption key must be distributed to the GitOps tool; people can forget to encrypt before commit (use pre-commit hooks) |
| **External Secrets Operator (ESO)** | Syncs values from an external secret manager (Vault or OpenBao, AWS Secrets Manager, Azure Key Vault, Google Secret Manager) into Kubernetes Secrets, driven by `ExternalSecret` and `SecretStore` resources | Git holds only references; central rotation and audit; one source of truth | Needs an external store and credentials to reach it; the final Kubernetes Secret still exists in etcd |

Pick by where the source of truth should live: Sealed Secrets or SOPS when Git is the store; ESO when a secret manager already is. Vault and OpenBao depth, dynamic secrets and the Secrets Store CSI driver belong to C21. Whichever you choose, the resulting Secret in the cluster is protected by RBAC and by the encryption at rest above.

### 4.9 Failures you now cause: policy timeouts and RBAC 403s

Tightening a cluster has two signature failures that application logs expose without explaining:

- **A network policy drop** looks like a timeout (`i/o timeout`, `connect timed out`) or a DNS failure (`Temporary failure in name resolution`, `no such host`). Packets are dropped silently; nothing is refused. Work from the failing Pod: can it resolve the name (`nslookup`), can it reach the IP and port (`nc -zv -w 3`), and which policies select the source and destination? Remember that **both ends** can drop: the source's egress and the destination's ingress.
- **An RBAC denial** looks like an HTTP 403 in a client library log: `configmaps "app-config" is forbidden: User "system:serviceaccount:brewbase:worker" cannot get resource "configmaps" in API group "" in the namespace "brewbase"`. The message is the diagnosis: the identity, the verb, the resource and the namespace. Confirm with `kubectl auth can-i get configmaps -n brewbase --as system:serviceaccount:brewbase:worker`, then add the single missing rule.

A subtle chain connects them: a Pod that talks to the **API server** under default-deny egress needs an egress rule to the API server's address, and a **missing RBAC rule only shows up after the network allows the request through**. Fix connectivity first, then permissions.

## 5. Architecture and working principles

### 5.1 Where a policy is enforced

The API server stores NetworkPolicy objects. A component of the CNI on each node watches them and translates them into packet filters: iptables or nftables rules and ipsets in Calico's standard dataplane, eBPF programs in Cilium's. The filter is applied at the **Pod's virtual network interface** on the node, for traffic leaving the Pod (egress) and arriving at it (ingress). Because enforcement is distributed and local, it adds no central bottleneck, but a policy update takes a short time to reach every node.

Two consequences for debugging: a packet crosses **two filters** when two Pods on different nodes talk (the sender's egress and the receiver's ingress), and traffic between a node and its own Pods, and the kubelet's health probes, is handled specially by most CNIs (typically allowed), which is why probes survive default deny while a monitoring Pod's scrapes do not.

### 5.2 The Brewbase allowed flows

Under default deny, the Brewbase namespace permits only the flows that the application's design requires:

```mermaid
%% C15-D16 Brewbase allowed traffic flows under default deny
%% Used in: C15-L22. Alt text: A topology diagram of the brewbase namespace under default deny. The worker may call inventory-api on port 5000, the queue on port 5672 and the Kubernetes API server on 6443; every pod may query CoreDNS in kube-system on port 53; a scraper in the monitoring namespace may call orders-api on port 8080; a pod in the default namespace is blocked from everything.
flowchart LR
    subgraph NSM["namespace monitoring"]
        SC["scraper (Prometheus stand-in)"]
    end
    subgraph NSB["namespace brewbase (default deny ingress and egress)"]
        OA["orders-api :8080"]
        IA["inventory-api :5000"]
        Q["queue :5672"]
        W["worker"]
    end
    subgraph NSK["namespace kube-system"]
        DNS["CoreDNS :53 udp and tcp"]
        API["kube-apiserver :6443"]
    end
    subgraph NSD["namespace default"]
        X["intruder pod"]
    end
    SC -->|"allowed: TCP 8080"| OA
    W -->|"allowed: TCP 5000"| IA
    W -->|"allowed: TCP 5672"| Q
    W -->|"allowed: TCP 6443 to API"| API
    OA -.->|"DNS"| DNS
    IA -.->|"DNS"| DNS
    W -.->|"DNS"| DNS
    X -. "blocked" .-> OA
    X -. "blocked" .-> Q
```

*Figure 1. The only flows that Brewbase needs; everything else is denied.*

How to read it:

1. Solid arrows are the allow rules you write: the scraper in `monitoring` reaches `orders-api` on 8080; the worker calls `inventory-api` on 5000, the queue on 5672 and the Kubernetes API server.
2. Dotted arrows are DNS lookups: every Pod needs egress to CoreDNS on UDP and TCP 53.
3. `orders-api` and `inventory-api` need ingress rules for the callers above and egress only for DNS; the stand-in `queue` accepts connections only from the worker.
4. The `intruder` Pod in `default` has no rule anywhere, so every attempt to reach Brewbase times out.
5. A real Brewbase also has `web`, PostgreSQL and the cache; each adds its own pair of rules (one egress on the caller, one ingress on the callee).

**Alt text:** a topology of four namespaces showing the single allowed path for each caller and a blocked intruder pod.

### 5.3 How the API server protects a Secret at rest

On a write, the API server serialises the object, passes the bytes of the configured resources (here `secrets`) to the **first provider**, and stores the result with a provider prefix in etcd; on a read it matches the prefix and decrypts. Only the API server holds the keys; etcd and its backups hold ciphertext. The configuration file is read at API server start, so changing it means restarting the API server (on a kubeadm or kind control plane the API server is a static Pod defined by a manifest in `/etc/kubernetes/manifests`; editing the manifest makes the kubelet restart it, C15-L02).

## 6. Real-world engineering examples

1. **The default-deny outage.** A security sprint applies default deny to all application namespaces on a Friday. By Monday every service reports `no such host`: nobody allowed DNS. The fix is a single namespace-wide `allow-dns-egress` policy, and the lesson is to roll out policies namespace by namespace with a test Pod first.
2. **The policy that did nothing.** A team writes careful policies for months. A penetration test shows any Pod can reach the database. The cluster's CNI never enforced NetworkPolicy. Their pipeline now includes a "deny test": a Pod that must fail to connect.
3. **The over-broad OR.** A policy meant to allow Prometheus from `monitoring` is written with two list items, so **every Pod** in `monitoring` can reach the application. A review that counts the hyphens catches it.
4. **The Secret in Git history.** A developer commits a database password in a Secret manifest and removes it in the next commit. The password is still in history and must be rotated. The team adopts SOPS for the few static secrets and the External Secrets Operator for secrets that live in the company's secret manager.

These are illustrative scenarios, not reports about named organisations.

## 7. Technical demonstration

All commands are for Linux (Ubuntu 24.04) on a kind cluster with Calico as the CNI (created by the lab's `setup.sh`). Outputs are typical.

### 7.1 Default deny, then watch it bite

```bash
kubectl create namespace demo
kubectl -n demo run web --image=docker.io/library/busybox:1.36 --labels app=web -- sh -c 'mkdir -p /tmp/w && echo hi > /tmp/w/index.html && httpd -f -p 8080 -h /tmp/w'
kubectl -n demo expose pod web --port 8080
kubectl -n demo run client --image=docker.io/library/busybox:1.36 --labels app=client -- sleep 3600
kubectl -n demo wait --for=condition=Ready pod/web pod/client --timeout=90s
kubectl -n demo exec client -- wget -qO- -T 3 http://web:8080/
```

```text
hi
```

Now apply default deny (section 4.1) in `demo` and retry:

```bash
kubectl -n demo exec client -- wget -qO- -T 3 http://web:8080/
```

```text
wget: bad address 'web'
command terminated with exit code 1
```

The error is **"bad address"**, a DNS failure, not "timeout", because under egress deny even the lookup is dropped. Add the DNS rule (section 4.3) and retry:

```text
wget: download timed out
command terminated with exit code 1
```

Now DNS works and the connection itself times out: egress from `client` is still denied.

### 7.2 Open exactly one flow, in both directions

```bash
cat <<'EOF' | kubectl apply -f -
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: client-to-web, namespace: demo}
spec:
  podSelector: {matchLabels: {app: client}}
  policyTypes: ["Egress"]
  egress:
    - to:
        - podSelector: {matchLabels: {app: web}}
      ports: [{protocol: TCP, port: 8080}]
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: web-from-client, namespace: demo}
spec:
  podSelector: {matchLabels: {app: web}}
  policyTypes: ["Ingress"]
  ingress:
    - from:
        - podSelector: {matchLabels: {app: client}}
      ports: [{protocol: TCP, port: 8080}]
EOF
kubectl -n demo exec client -- wget -qO- -T 3 http://web:8080/
```

```text
hi
```

Two policies, one per end. Try the same from a Pod in another namespace and it still times out; that is the deny doing its work.

### 7.3 Prove a Secret is plain text in etcd, then encrypt it

On a kind cluster, find the etcd Pod and read the raw value (kind control-plane node name `c15-lab22-control-plane` in the lab):

```bash
kubectl create secret generic db-credentials -n demo --from-literal=password=lab-only-demo
docker exec c15-lab22-control-plane crictl ps --name etcd -q
docker exec c15-lab22-control-plane crictl exec <etcd-container-id> etcdctl \
  --endpoints=https://127.0.0.1:2379 --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt --key=/etc/kubernetes/pki/etcd/server.key \
  get /registry/secrets/demo/db-credentials --print-value-only
```

Before encryption the output contains the readable string `lab-only-demo` between protobuf bytes. After you configure encryption (lab step 8) and rewrite the Secret (`kubectl get secrets -A -o json | kubectl replace -f -`), the same command prints bytes that start with `k8s:enc:secretbox:v1:key1:` followed by unreadable ciphertext. The API still returns the decoded value to authorised users; only the stored form changed.

The configuration steps, performed on the control-plane node, are: write `/etc/kubernetes/enc/enc.yaml` (an EncryptionConfiguration like section 4.7 with a random 32-byte key), add `--encryption-provider-config=/etc/kubernetes/enc/enc.yaml` to `/etc/kubernetes/manifests/kube-apiserver.yaml`, add a `hostPath` volume and a `volumeMounts` entry for `/etc/kubernetes/enc`, and wait for the API server Pod to restart. Mistakes here take the API server down, so edit a copy first and keep the original.

### 7.4 Reading a 403 from the application side

```bash
kubectl -n demo run apicheck --rm -it --restart=Never --image=docker.io/curlimages/curl:8.10.1 -- \
  sh -c 'curl -sS --cacert /var/run/secrets/kubernetes.io/serviceaccount/ca.crt -H "Authorization: Bearer $(cat /var/run/secrets/kubernetes.io/serviceaccount/token)" https://kubernetes.default.svc/api/v1/namespaces/demo/configmaps'
```

```text
{ "kind": "Status", "apiVersion": "v1", "status": "Failure", "message": "configmaps is forbidden: User \"system:serviceaccount:demo:default\" cannot list resource \"configmaps\" in API group \"\" in the namespace \"demo\"", "reason": "Forbidden", "code": 403 }
```

The reply is the diagnosis. (This only works with egress to the API server open; under default deny you would first see a timeout.)

## 8. Hands-on lab

**Lab C15-LAB22, Break the cluster: default deny broke the coffee shop** (tier `local-k8s`, free, about 90 to 120 minutes, **broken start**). Folder: `labs/LAB22_Break_The_Cluster_Default_Deny_Broke_The_Coffee_Shop/`.

`setup.sh` creates a kind cluster **without its default CNI**, installs Calico v3.33.1, deploys stand-in Brewbase services (`orders-api`, `inventory-api`, `queue`, `worker`, a `scraper` in a `monitoring` namespace) and then plays the part of the teammate: it applies default-deny policies to `brewbase` and gives the worker a tighter RBAC role. The worker's log now says the order flow is broken. You will:

1. Read the worker's log and the symptoms; find which flows are missing (DNS egress, worker to queue, worker to `inventory-api`, worker to the API server, the monitoring scrape) and the RBAC denial, in the right order.
2. Fix each with the smallest policy or rule that works. Do **not** delete the default-deny policies.
3. Confirm a test Pod in the `default` namespace is still blocked.
4. Turn on Secret encryption at rest on the kind control plane and show ciphertext in etcd.

`check.sh` fails right after setup and passes when the order flow works, the intruder is blocked and etcd holds ciphertext. `solution.sh` applies the reference fix. The **SIM-K8S** simulation (coming on the website) will let you predict which connections a set of policies allows, then check.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `no such host`, `bad address`, `Temporary failure in name resolution` | Egress to CoreDNS denied | Add a DNS egress policy (UDP and TCP 53 to `k8s-app=kube-dns` in `kube-system`) |
| Timeout after DNS works | Egress denied at the source, ingress denied at the destination, or both | Add or check **both** rules |
| Policy exists but traffic is not blocked | CNI does not enforce NetworkPolicy | Use Calico or Cilium; run a deny test |
| Policy allows far more than intended | Two list items (OR) where one (AND) was meant | Merge `namespaceSelector` and `podSelector` into one item |
| `namespaceSelector` matches nothing | Wrong label | Use `kubernetes.io/metadata.name: <ns>` |
| App cannot reach the Kubernetes API under egress deny | No rule for the API server address | Allow `ipBlock` to the API server endpoint on TCP 6443 (see `kubectl get endpoints kubernetes`) |
| Probes fail after deny | Rare; some CNIs filter node-to-Pod traffic | Check the CNI's handling of host traffic |
| 403 `Forbidden` in an application log | Missing RBAC rule for the ServiceAccount | `kubectl auth can-i ... --as system:serviceaccount:ns:sa`, add one rule |
| API server does not start after editing the manifest | YAML error, wrong path or missing volume mount for the encryption file | Restore the backup copy of the manifest; check `crictl logs` |
| Old Secrets still plain in etcd after enabling encryption | Existing objects were not rewritten | `kubectl get secrets -A -o json \| kubectl replace -f -` |
| `SealedSecret` will not decrypt in another cluster | It is encrypted to one controller's key | Reseal for the target cluster or share the key deliberately |

## 10. Best practices

- **Default deny per namespace, then allow explicitly**, including DNS, ingress from the gateway (C15-L11) and monitoring scrapes.
- **Roll out one namespace at a time** with a test Pod, and run a **deny test** in CI so you know the CNI really enforces.
- **Write policies close to the application** (the Helm chart or Kustomize base) so they ship and change with the service.
- **Select with `kubernetes.io/metadata.name`**, and review every list item for AND versus OR.
- **Encrypt Secrets at rest with KMS v2** where a KMS is available; otherwise `secretbox` with a protected key file; rotate keys and re-encrypt existing data; protect etcd backups.
- **Never commit plain Secrets.** Choose Sealed Secrets, SOPS or ESO deliberately; rotate anything that ever reached Git.
- **Treat 403s and timeouts as signals.** Read the identity, verb and resource in a 403; look at both ends of a timeout.
- Combine with L20 and L21: RBAC for who, Pod security for what, NetworkPolicy for where.

## 11. Knowledge check

1. A namespace has one NetworkPolicy with `podSelector: {}` and `policyTypes: ["Ingress"]` and no `ingress` rules. What is the effect on Pods in the namespace? (a) nothing (b) all ingress denied, egress unaffected (c) all ingress and egress denied (d) only cross-namespace ingress denied.
2. After applying default deny for egress, an application reports `bad address` for a Service name. What is missing, and exactly what rule fixes it?
3. Explain the difference between these two `from` blocks and say which is wider: (i) one item containing both `namespaceSelector` and `podSelector`; (ii) two items, one with each selector.
4. Two policies select the same Pod: one allows ingress from `app=a`, the other from `app=b`. Which sources are allowed? Can the second policy block `app=a`?
5. Why can a cluster accept NetworkPolicy objects and still allow all traffic? How would you prove enforcement works?
6. What is the difference between base64 encoding and encryption at rest for a Secret, and what does the first provider in an `EncryptionConfiguration` do?
7. Put the steps of rotating an encryption key in the right order, and say why `identity: {}` is usually kept last during the migration.
8. Compare Sealed Secrets, SOPS with age and the External Secrets Operator in one sentence each, and say when you would choose ESO.
9. Scenario: the worker log shows `configmaps "brewbase-config" is forbidden: User "system:serviceaccount:brewbase:worker" cannot get resource "configmaps" ...`. Which command confirms the diagnosis, what do you add, and why might you not have seen this error earlier?

Answers are in `exercises/L22_answers.md`.

## 12. Practical assignment

Brewbase gains a `web` front end and a PostgreSQL stand-in, `postgres`, in `brewbase`. On the lab cluster (after the lab, or on a fresh Calico kind cluster):

1. Write NetworkPolicies so that: the Gateway namespace (label `kubernetes.io/metadata.name: gateway-system`) may reach `web` on 8080; `web` may reach `orders-api` on 8080; `orders-api` may reach `postgres` on 5432 and nothing else except DNS; and no other Pod may reach `postgres`.
2. Provide a **deny test script** (`deny-test.sh`) with four pods or `kubectl exec` calls that prove two allowed and two blocked paths, exiting non-zero when a result is wrong.
3. Write one page that compares Sealed Secrets, SOPS and ESO for Brewbase's two real secrets (the PostgreSQL password, which changes yearly, and an API key for a notification provider that rotates monthly in a company secret manager) and recommends one approach for each, with the reasons.

Acceptance criteria: the allowed paths work and the blocked ones time out within 3 seconds; every policy has a short comment saying which design flow it implements; the comparison names at least one risk per tool. Hints: `exercises/L22_hints.md`; reference solution: `exercises/L22_solution.md`.

## 13. Lesson summary

- Pods are open until selected by a NetworkPolicy; selection isolates per direction; policies only add allows; they are stateful and act on Pod traffic.
- The standard pattern is default deny for ingress and egress plus explicit allows, always including DNS (UDP and TCP 53 to CoreDNS) and the API server for Pods that call it.
- Within one `from`/`to` item selectors are ANDed, across items they are ORed; select namespaces by `kubernetes.io/metadata.name`; use `ipBlock` for non-Pod peers.
- The CNI enforces policy (Calico, Cilium do; some plugins do not); test that a deny really denies. AdminNetworkPolicy adds cluster-level rules, depending on CNI support.
- Secrets are base64, not encrypted; enable encryption at rest with an `EncryptionConfiguration` (secretbox locally, KMS v2 for envelope encryption), rotate in order and re-encrypt existing data.
- Keep secrets out of Git with Sealed Secrets, SOPS or External Secrets Operator; C21 covers Vault and OpenBao.
- Timeouts point at policies (check both ends); a 403 names the identity, verb and resource: fix the network first, then RBAC.

## 14. Further learning

- Kubernetes documentation (`k8s_docs`): "Network Policies" and "Encrypting Confidential Data at Rest", https://kubernetes.io/docs/home/ (Kubernetes project).
- Kubernetes Security Checklist (`k8s_security_checklist`): network and Secrets sections, https://kubernetes.io/docs/concepts/security/security-checklist/ (Kubernetes project).
- A visual guide on troubleshooting Kubernetes deployments (`learnk8s_troubleshooting`), https://learnkube.com/troubleshooting-deployments (LearnKube).
- Optional: C21 for Vault and OpenBao, C04 for the networking underneath, and C15-L28 for platform-wide DNS and policy failures.
