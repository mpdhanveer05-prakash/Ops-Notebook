---
id: C15-L12
course: C15
module: C15-M3
title: Troubleshooting Service and Gateway traffic
level: advanced
type: hands-on
estimated_minutes: 120
prerequisites: [C15-L11, C15-L10]
environment: local-k8s
cost: "Free. A kind cluster with Envoy Gateway and cert-manager; the setup script builds it and injects five faults."
tools: ["kind v0.33.0", "kubectl", "curl", "a debug pod (curlimages/curl)", "kubectl get events", "Envoy Gateway v1.10.0"]
diagrams: [C15-D10]
labs: [C15-LAB12]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Troubleshooting Service and Gateway traffic

## 1. Lesson introduction

It is Monday morning and the Brewbase staging cluster has a new Gateway. `https://brewbase.localtest.me/` returns a 503, `/api/orders` returns a 404, and the on-call engineer has been staring at pod logs for twenty minutes. The pods are all `Running`. The logs are quiet. Nothing in them can explain the problem, because the traffic never reached them.

Most Kubernetes traffic faults are not application bugs. They sit **between** the client and the pod: a label that does not match, a port that is off by one, a route attached to the wrong listener, a missing permission, a DNS setting. Each leaves a specific fingerprint in an HTTP status code, a status condition or an event. Engineers who know the fingerprints find the failing hop in minutes; engineers who read logs first lose hours.

This lesson gives you a method (**outside-in**, hop by hop), a catalogue of the common faults with their fingerprints, and the commands that expose them. Then you apply it in a broken-cluster lab where Brewbase has five seeded faults and you start from the symptom alone. You finish by writing an **incident note** that names the failing hop and the evidence for each, the document an on-call engineer hands to the next person.

**The problem this lesson solves:** finding where traffic stops, quickly and with evidence, instead of guessing.

## 2. Prerequisites

- [C15-L11](L11_Gateway_API_Getting_Traffic_Into_The_Cluster.md): Gateway, listeners, HTTPRoute, ReferenceGrant and their status conditions.
- [C15-L10](L10_The_Pod_Network_CNI_Plugins_Under_The_Hood.md): the pod network, so you can tell "the route is wrong" from "the network is wrong", and capture with `tcpdump` or Hubble when needed.
- [C15-L09](L09_Services_EndpointSlices_And_Cluster_DNS.md): Services, EndpointSlices and CoreDNS.

**Self-check:**

1. What object lists the pod IPs behind a Service? (EndpointSlice.)
2. What does `kubectl get pods --show-labels` help you check? (Whether pod labels match a Service selector.)
3. What does an HTTP 404 from a reverse proxy mean, compared with a 503? (404: no rule matched the request; 503: a rule matched but no usable backend.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply an outside-in method (Gateway, Route status, Service, EndpointSlice, pod, container port) to find where traffic stops.
2. Diagnose selector mismatches, wrong `targetPort`s, unready backends, unattached routes and DNS search-path issues from status conditions and events.
3. Write an incident note that identifies the failing hop and the evidence for it.

## 4. Conceptual explanation

### 4.1 Outside-in versus inside-out

There are two ways to follow a request.

**Inside-out** starts at the application: read its logs, exec into the pod, check its configuration, and work outwards. It is right when you already know the request *reached* the application (it logs the request, or you see errors there).

**Outside-in** starts where the client starts and walks inward, asking at each hop: "did the request get this far, and what did this component do with it?" It is right when you do not know where the request stops, which is the usual situation. It has three advantages: it matches what the user experiences; every hop has a *cheap observable* (a status code, a condition, an object list); and it **bisects**: if hop 3 works and hop 4 does not, the fault is between them, and you can ignore everything else.

The hops for a Brewbase request through a Gateway are:

1. DNS name and client to the Gateway's address (and TLS).
2. The Gateway and its listener.
3. The route: did it attach (`Accepted`), do its references resolve (`ResolvedRefs`), did a rule match?
4. The Service the route points at.
5. The Service's EndpointSlices: are there ready endpoints?
6. The pod: is it Ready, is the container healthy?
7. The container's port: does the process listen where the Service sends traffic?
8. The application's own dependencies (another Service, a database), which repeat the same hops from the application's point of view, including DNS.

The diagram turns this into a decision flow.

```mermaid
%% C15-D10 Outside-in traffic debugging path
%% Used in: C15-L12. Alt text: A flowchart of questions walking inward from the client: does the Gateway have an address and is it Programmed, is the route Accepted and its references resolved, does the Service have endpoints, are the pods Ready, does the container listen on the target port, and does DNS resolve; each failed question names the object to fix.
flowchart TD
    start["Symptom: client gets an error or timeout"] --> q1{"Gateway Programmed and reachable?"}
    q1 -->|no| f1["Fix Gateway, listener, TLS Secret, controller pods"]
    q1 -->|yes| q2{"HTTP status from the Gateway?"}
    q2 -->|"404: no rule matched"| q3{"HTTPRoute Accepted?"}
    q3 -->|no| f2["Fix parentRef, sectionName, hostnames, allowedRoutes"]
    q3 -->|yes| f2b["Fix matches: host, path, header"]
    q2 -->|"500: bad backend reference"| q4{"ResolvedRefs True?"}
    q4 -->|no| f3["Create backend or ReferenceGrant; fix Service name and port"]
    q2 -->|"503: no healthy upstream"| q5{"EndpointSlice has ready endpoints?"}
    q5 -->|no| q6{"Pods Ready?"}
    q6 -->|"no pods match"| f4["Fix Service selector or namespace"]
    q6 -->|"pods not Ready"| f5["Fix readiness probe, crash, image"]
    q5 -->|yes| q7{"Container listens on targetPort?"}
    q7 -->|no| f6["Fix targetPort or named port"]
    q2 -->|"502 or 504 from the app"| q8{"Does the app resolve and reach its dependencies?"}
    q8 -->|"DNS fails"| f7["Fix CoreDNS, Corefile, ndots"]
    q8 -->|"connection refused or timeout"| f8["Repeat this path for the next Service"]
    classDef fix fill:#dcfce7,stroke:#166534,color:#1c1917
    class f1,f2,f2b,f3,f4,f5,f6,f7,f8 fix
```

*Figure C15-D10: the outside-in path. Start at the symptom, ask each question in order, and fix the object named at the first "no".*

1. Note the exact symptom: status code, error text, timeout or connection refused.
2. Check the Gateway is `Programmed` and the client reaches it. If not, fix the Gateway, listener, TLS Secret or controller.
3. Read the status code the Gateway returns: it points at the hop.
4. 404 means no rule matched: check route `Accepted` (parentRef, listener, hostnames), then the matches.
5. 500 from the proxy for a route that matched means a bad backend reference: `ResolvedRefs`, grants, Service name and port.
6. 503 means no usable upstream: look at EndpointSlices, then Pod readiness, then selectors.
7. If endpoints exist but connections fail, compare `targetPort` with the port the container listens on.
8. 502 or 504 with a healthy-looking path often means the application's own dependency failed: repeat the method from the application's side, starting with DNS.

*Alt text: A decision flowchart from the symptom through Gateway, route status, Service endpoints, pod readiness, container port and DNS; each failing question names the object to fix.*

### 4.2 What each HTTP status says about the hop

These codes are what an Envoy-based Gateway such as Envoy Gateway returns; other implementations follow the Gateway API specification closely but may differ in detail, so confirm on your own cluster.

| Status at the Gateway | Likely meaning | First command |
|---|---|---|
| Connection refused or timeout to the Gateway | Gateway address not reachable, listener port not open, proxy pods down | `kubectl -n infra get gateway`; proxy Service and pods in the controller namespace |
| TLS error | Certificate not served or not trusted, wrong SNI, Secret missing | `kubectl -n infra describe gateway`; `curl -v` |
| **404** | No route rule matched host, path or header, or the route never attached | `kubectl describe httproute` (look at `Accepted`) |
| **500** | A rule matched but its backend reference is invalid (Service missing, not permitted) | `ResolvedRefs` condition |
| **503** | A rule matched and the backend is valid, but there is no healthy endpoint | `kubectl get endpointslices -l kubernetes.io/service-name=<svc>` |
| **502 / 504** | The upstream answered badly or too slowly: the application or its own dependency | Application logs, then the same method from its side |

### 4.3 Service with no endpoints

A Service is only a selector plus ports; the **EndpointSlice** controller keeps the list of ready pod IPs. An empty list is the most common cause of 503.

```bash
kubectl -n brewbase get svc inventory -o wide
kubectl -n brewbase get endpointslices -l kubernetes.io/service-name=inventory
kubectl -n brewbase get pods --show-labels
```

The `SELECTOR` column of `get svc -o wide` shows what the Service looks for; `--show-labels` shows what pods have. Causes of an empty or short list:

- **Selector typo or label mismatch** (`app: inventry`). The Service selects nothing. `kubectl get pods -l <selector>` returns no pods.
- **Wrong namespace.** A Service selects pods only in its own namespace.
- **Pods not Ready.** Only ready pods are listed as ready endpoints; the others appear with `ready: false` or not at all. `kubectl describe pod` shows the failing readiness probe.
- **Pod not scheduled or crashing.** There is no pod to list.

Endpoints, not Services, are what proxies use, so "the Service exists" proves nothing.

### 4.4 targetPort versus containerPort, and named ports

A Service's `port` is what clients call; `targetPort` is the port **on the pod** where traffic is sent. `containerPort` in a pod spec is documentation and a name for the port: it does not open anything. The process must actually listen on the port the Service targets. If `targetPort` is 8080 and the process listens on 5678, endpoints are *present and ready* (the pod is healthy) but every connection is refused: a 503 with a populated EndpointSlice, which is why you check endpoints first and the port second.

Find the truth by looking from the inside:

```bash
kubectl -n brewbase get svc web -o jsonpath='{.spec.ports}'
kubectl -n brewbase get endpointslices -l kubernetes.io/service-name=web -o jsonpath='{.items[*].ports}'
kubectl -n brewbase exec deploy/web -- sh -c 'netstat -tln 2>/dev/null || ss -tln'
```

(Many minimal images have neither tool; use `kubectl debug` with an ephemeral container that shares the pod's network namespace, or `kubectl port-forward` to the pod and `curl localhost`.) **Named ports** add a typo risk: `targetPort: http` must match a `name: http` on a container port in the pods; a mismatch yields a Service with no usable port, shown as an empty `ports` list in the EndpointSlice.

### 4.5 Route attachment and references

Chapter C15-L11 introduced the conditions. The failure modes to recognise:

| Condition and reason | Cause | Fix |
|---|---|---|
| `Accepted False`, `NoMatchingParent` | `parentRefs` names a Gateway or `sectionName` that does not exist | Correct the name and namespace |
| `Accepted False`, `NotAllowedByListeners` | Listener `allowedRoutes` does not admit the route's namespace | Label the namespace or change `allowedRoutes` |
| `Accepted False`, `NoMatchingListenerHostname` | Route `hostnames` do not intersect the targeted listener's hostname (often a route attached to the *wrong listener*) | Attach to the right listener (`sectionName`) or fix hostnames |
| `ResolvedRefs False`, `BackendNotFound` | The Service name or namespace is wrong | Correct the reference |
| `ResolvedRefs False`, `RefNotPermitted` | Cross-namespace backend without a ReferenceGrant | Grant in the backend's namespace |
| Gateway `Programmed False` about a certificate | TLS Secret missing, in the wrong namespace, or not permitted | Put the Secret with the Gateway or add a grant |

A subtle one: an `Accepted` route can still serve a 404 if no `match` fits the request. Compare the failing request literally with the rule: scheme and port are irrelevant, but `Host`, path prefix boundaries (`/api/orders` does not match `/api/orders2`) and headers all count.

### 4.6 DNS inside the cluster

Pods resolve names through CoreDNS, whose address is written into each pod's `/etc/resolv.conf`:

```bash
kubectl -n brewbase exec deploy/orders-api -- cat /etc/resolv.conf
```

```text
search brewbase.svc.cluster.local svc.cluster.local cluster.local <possibly more from the node>
nameserver <the kube-dns Service IP>
options ndots:5
```

Two behaviours explain most DNS faults:

- **Search paths and `ndots:5`.** A name with fewer than 5 dots is tried with each search suffix **before** it is tried as written. So `inventory` becomes `inventory.brewbase.svc.cluster.local`, which is why short Service names work. But an external name like `api.example.com` (2 dots) is first tried as `api.example.com.brewbase.svc.cluster.local`, `...svc.cluster.local`, `...cluster.local` and so on; each is a failed lookup (an NXDOMAIN) before the real one, and each is repeated for both A and AAAA records. The symptom is added latency, and extra load on CoreDNS, for every external call. Fixes: write the name with a trailing dot (`api.example.com.`), lower `ndots` in the pod's `dnsConfig`, or cache.
- **CoreDNS itself.** It is a Deployment in `kube-system` configured by the `coredns` ConfigMap (the Corefile). If the `kubernetes` plugin line is wrong (a typo in the cluster domain), Service names stop resolving while external names still work, because those are handled by the `forward` plugin. Look at CoreDNS pod logs, run a lookup from a debug pod (`nslookup kubernetes.default`), and read the Corefile.

```bash
kubectl run dnscheck --rm -it --restart=Never --image=busybox:1.37 -- nslookup kubernetes.default
kubectl -n kube-system logs -l k8s-app=kube-dns --tail=30
kubectl -n kube-system get configmap coredns -o yaml
```

A useful split: if `kubernetes.default` fails but `example.com` works, suspect the Corefile's `kubernetes` block; if both fail, suspect CoreDNS pods, the kube-dns Service or the network path to it (C15-L10).

## 5. Architecture and working principles

### 5.1 Bisecting the path with a debug pod

The outside-in method works best when you can test each hop separately. A throw-away pod gives you a vantage point inside the cluster:

```bash
kubectl run debug --rm -it --restart=Never --image=curlimages/curl:8.11.1 --command -- sh
```

From inside it you can call a Service by name, by ClusterIP and by pod IP, which splits the problem:

| Test from the debug pod | If it works | If it fails |
|---|---|---|
| `curl http://<pod-ip>:<port>/` | The container serves on that port | Process, port or network to the pod |
| `curl http://<service>.<ns>:<port>/` | Service, selector, endpoints and DNS are fine | Service layer or DNS (then try the ClusterIP) |
| `curl http://<cluster-ip>:<port>/` | The Service works; the failure was DNS | kube-proxy/eBPF rules, endpoints, targetPort |
| `curl --resolve ... https://<gateway>` from outside | Gateway and route work | Gateway or route |

Every line that works eliminates all hops before it. Three tests usually isolate the fault.

### 5.2 Events and status: the cluster tells you what it tried

```bash
kubectl get events -A --field-selector type=Warning --sort-by=.lastTimestamp
kubectl get events -n brewbase --field-selector involvedObject.name=inventory
kubectl describe svc inventory -n brewbase
kubectl describe httproute brewbase -n brewbase
```

`--field-selector` narrows events by type or object; `describe` shows an object's recent events at the bottom and, for Gateway API objects, the conditions with reasons and messages. Events expire (by default after about an hour), so capture them early in an incident. For CNI-level doubt use Hubble or `tcpdump` as in C15-L10: a dropped flow with a policy verdict is a different fault from a refused connection.

### 5.3 Priorities during an incident

Fix order matters. Restore service first with the smallest safe change, record what you changed, then make the durable fix. Do **not** change several things at once: if traffic recovers you will not know which change did it, and an unneeded change is a new risk. The lab has five faults on overlapping paths: fix one, retest, and the symptom often changes (404 becomes 500 becomes 502). A symptom that *changes* is progress; a symptom that stays identical means your change was not the cause.

### 5.4 The incident note

Write the note as you go, not afterwards. A good one has five parts: **Symptom** (what the user saw, with exact status codes), **Timeline** (what you checked and changed, in order), **Causes** (each failing hop with its evidence: the command and the line of output), **Fix** (what you changed) and **Prevention** (how to catch it earlier: a status check in the pipeline, a policy, a test). Evidence means pasted output, not adjectives. The note, not memory, is what the next engineer reads (C15-L28 and C22 return to incident practice).

## 6. Real-world engineering examples

**The label rename.** A refactor renames the pod label `app` to `app.kubernetes.io/name` in the Deployment template but not in the Service selector. Pods roll out healthy, the old pods terminate, the Service ends up with no endpoints, and a rolling update that looked fine turns into a 503. A post-deploy check on EndpointSlice counts would have caught it before the old pods went away.

**The port that moved.** A new image listens on 8080 instead of 80. The team changes `containerPort` in the manifest (which has no effect) and leaves `targetPort: 80`. Readiness uses a TCP probe on 8080 and passes, endpoints are ready, and all traffic is refused. The lesson: probes and Services must agree on the port the process really uses.

**Route attached to the wrong listener.** A platform team adds an internal listener to the shared Gateway. A tenant copies a route example that names `sectionName: internal`. The route is `Accepted: False` with a hostname mismatch, and the site returns 404 for exactly that tenant.

**Slow only for external calls.** A service calls a payment provider at `api.pay.example.com` and p99 latency is 5 seconds higher than in staging. Production nodes have a long search list and a CoreDNS under load; each call triggers several failed lookups before the real one. Trailing dots in the client configuration and a node-local DNS cache fix it.

## 7. Technical demonstration

A compact walk through the method on one failing path (shapes only, no captured output).

```bash
# 1. the symptom, from outside
curl -s -o /dev/null -w '%{http_code}\n' --cacert ca.crt --resolve brewbase.localtest.me:18443:127.0.0.1 https://brewbase.localtest.me:18443/api/inventory
# 503
# 2. the Gateway and the route
kubectl -n infra get gateway brewbase-gw
kubectl -n brewbase describe httproute inventory | grep -A8 "Parents"
# Accepted True, ResolvedRefs True  -> the route is fine
# 3. the Service and its endpoints
kubectl -n brewbase get svc inventory -o jsonpath='{.spec.selector}{"\n"}'
kubectl -n brewbase get endpointslices -l kubernetes.io/service-name=inventory
# selector {"app":"inventry"}   endpoints: <none>
# 4. what pods actually carry
kubectl -n brewbase get pods --show-labels
# app=inventory
```

Reading it: a 503 with an `Accepted` route points at the endpoints; the selector says `inventry`, the pods say `inventory`; the fix is `kubectl -n brewbase patch svc inventory -p '{"spec":{"selector":{"app":"inventory"}}}'`. Retest from outside, and note that the symptom for this path is gone.

For a `targetPort` fault, step 3 shows endpoints but the debug-pod test `curl http://<pod-ip>:<containerPort>` works while `curl http://<service>` is refused, and `kubectl get svc -o jsonpath='{.spec.ports}'` shows a `targetPort` different from the port the process listens on.

For a DNS fault: `kubectl exec deploy/orders-api -- nslookup inventory.brewbase.svc.cluster.local` fails, `kubectl run ... nslookup kubernetes.default` fails, CoreDNS logs show no matching zone, and the Corefile's `kubernetes` line carries a wrong domain.

## 8. Hands-on lab

**C15-LAB12: Break the cluster: brewbase.localtest.me returns 404 and 503** (local-k8s, free, 60-90 minutes). Folder: `labs/LAB12_Break_The_Cluster_Brewbase_Returns_404_And_503/`. This is a **broken-start** lab: `setup.sh` builds a working Gateway stack with stand-in Brewbase services and then injects five faults without telling you which. You see only the symptoms, restore end-to-end traffic over HTTPS, and write `incident.md` with the five sections. `check.sh` fails after setup and passes after your fixes. The reference `solution.sh` shows the fixes. Do not read the scripts before you try: they contain the answers. SIM-K8S simulations on the website will offer a no-cluster version of this exercise.

The scripts were written without Docker and have not been run end to end.

## 9. Common mistakes and troubleshooting

| Mistake | Why it hurts | Better |
|---|---|---|
| Reading application logs first | Traffic may never reach the pod | Walk outside-in; logs when the request is known to arrive |
| "The Service exists, so it is fine" | A Service with no endpoints is a black hole | Check the EndpointSlice |
| Changing `containerPort` to fix a port problem | It documents, it does not listen | Change the process or `targetPort` |
| Fixing three things at once | You cannot tell what worked | One change, one retest |
| Ignoring route status | The cluster already told you the cause | `kubectl describe httproute` first |
| Using `-k` or disabling TLS while debugging | Hides certificate faults | Keep `--cacert` |
| Restarting pods "to see" | Destroys evidence, hides selector faults | Read, then act |
| Blaming the network | Most faults are objects | Only capture packets after the objects check out |

## 10. Best practices

- Keep one standard order of checks and put it in the on-call runbook; share the flow diagram.
- Add automated post-deploy checks: route `Accepted` and `ResolvedRefs`, and a minimum number of ready EndpointSlice endpoints per Service.
- Use consistent labels and a single labelling convention, validated by policy or linting, so selectors do not drift.
- Prefer named ports with a standard name (`http`), and make probes use the same port as the Service.
- Keep a `curlimages/curl` or `netshoot` debug image allowed on your registry, and know `kubectl debug`.
- Capture events and status into the incident note immediately; events expire.
- Alert on user-visible symptoms (error rate at the Gateway) and keep the status checks for diagnosis.
- Write blameless incident notes with evidence; they become the prevention list.

## 11. Knowledge check

1. A request through the Gateway returns 404. List the first two things you check and the command for each.
2. A request returns 503, the route is `Accepted` and `ResolvedRefs` is True, and `kubectl get endpointslices` for the Service shows no endpoints. Name two possible causes and how to tell them apart.
3. A Service has endpoints, all pods are Ready, and every request returns 503 with "connection refused" in the proxy log. What do you compare, and with which commands?
4. A Service's `targetPort` is the name `http`, but the container port is named `web`. What happens?
5. Explain why `nslookup api.example.com` from a pod can take several queries when `ndots` is 5. Give two ways to remove the overhead.
6. `nslookup kubernetes.default` fails in every pod but `nslookup example.com` works. Where do you look first?
7. (Scenario) After the first fix the symptom changes from 404 to 500. Is that good or bad? Explain.
8. Which condition and reason would you expect for a route attached to a listener whose hostname differs from the route's?
9. Write the five headings of an incident note and say what evidence belongs under "Causes".
10. Why is "restart the pods" a poor first move for a 503?

Answers: `exercises/L12_answers.md`.

## 12. Practical assignment

**Scenario.** You are on call for Brewbase staging. `https://brewbase.localtest.me/` returns 503, `/api/inventory` returns 503 and `/api/orders` returns 404.

**Task.** Run `setup.sh` of C15-LAB12, restore service using the outside-in method, and write `~/c15-lab12/incident.md` with the sections `## Symptom`, `## Timeline`, `## Causes`, `## Fix`, `## Prevention`. Each of the five faults must appear in **Causes** with the command and output line that proved it.

**Acceptance criteria** (`check.sh`): `GET /` returns `web`; `GET /api/inventory` returns `reserved`; `POST /api/orders` returns 200 with `reserved` (the order path reaches inventory through DNS); `incident.md` has the five headings, at least 150 words, and names the selector, `targetPort`, listener or `sectionName`, `ReferenceGrant` and CoreDNS or Corefile. Hints and a reference solution are in `exercises/L12_hints.md` and `exercises/L12_solution.md`.

## 13. Lesson summary

- Walk outside-in; each hop has a cheap observable, and a working hop eliminates everything before it.
- 404: no rule or unattached route. 500: bad backend reference. 503: no healthy endpoints (or a refused port). 502 or 504: the application or its dependency.
- A Service without endpoints is the commonest 503: compare the selector with pod labels; check readiness.
- `targetPort` must match the port the process listens on; `containerPort` documents it, nothing more.
- Route conditions `Accepted` and `ResolvedRefs` carry reasons that name the fault.
- `ndots:5` adds failed lookups for external names; a wrong `kubernetes` line in the Corefile breaks Service names only.
- Change one thing at a time; write the incident note with evidence as you go.

## 14. Further learning

Optional.

- **A visual guide on troubleshooting Kubernetes deployments** (LearnKube): https://learnkube.com/troubleshooting-deployments - a flow chart that complements the outside-in path.
- **Kubernetes documentation** (Kubernetes project): https://kubernetes.io/docs/home/ - "Debug Services" and "Debugging DNS Resolution" tasks.
- **Kubernetes Failure Stories** (community): https://k8s.af/ - real postmortems; read two and find the failing hop in each.
