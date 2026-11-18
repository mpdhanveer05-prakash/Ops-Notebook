# C15-L28 assignment hints

Open one hint at a time, after a real attempt.

<details>
<summary>Hint 1: scoping and prioritising before you touch anything</summary>

Before running any fix command, write the fault list and your priority order. The question to answer for each fault: does it affect all workloads (foundation) or one workload (isolated)? A DNS fault affecting all pods comes before a webhook fault affecting only new deployments, which comes before a degraded node affecting only pods scheduled there. Write three one-sentence reasons for your ordering and keep them in the shared notes.
</details>

<details>
<summary>Hint 2: diagnosing DNS failures</summary>

Start at the CoreDNS pods: `kubectl get pods -n kube-system -l k8s-app=kube-dns`. If they are not Running, check `kubectl describe pod <coredns-pod> -n kube-system` for the event log. If running but not resolving, check the Corefile: `kubectl get configmap coredns -n kube-system -o yaml`. Test from inside a pod: `kubectl run -it --rm dns-test --image=busybox:1.36 -- nslookup kubernetes.default.svc.cluster.local`. An NXDOMAIN or timeout confirms the problem is in CoreDNS or its upstream, not in the client pod.
</details>

<details>
<summary>Hint 3: diagnosing a blocked webhook</summary>

Identify the webhook configuration: `kubectl get mutatingwebhookconfigurations,validatingwebhookconfigurations`. For each webhook, check whether its Service exists: `kubectl get svc -n <namespace> <service-name>`. If the Service is missing, check whether the webhook has `failurePolicy: Fail` (the default) — if so, every new object creation in the matched scope is blocked. Temporarily patch it to `Ignore` to unblock deployments while you restore the Service.
</details>

<details>
<summary>Hint 4: diagnosing a NotReady node</summary>

SSH into the node: `docker exec -it <node-name> bash`. Check: `systemctl status kubelet`, `journalctl -u kubelet -n 50`, `crictl ps`, `df -h`, `free -m`. The kubelet's reason for the NotReady condition is in `kubectl describe node <name>` under Conditions. Fix the root cause (restart kubelet, free disk, renew certificates) and wait for the node to transition to Ready: `kubectl wait --for=condition=Ready node/<name> --timeout=120s`.
</details>

<details>
<summary>Hint 5: writing the postmortem draft</summary>

A blameless postmortem focuses on systems and processes, not on individuals. For the timeline, include: (1) first alert or report with time; (2) scoping decision; (3) each diagnostic command and its output; (4) each fix and its effect; (5) confirmation the fault was resolved. For root causes, ask "why" at least three times (5-whys method). For action items, every item must have an owner (a team, not "someone"), a due date, and a measurable outcome ("alert firing within 2 minutes of CoreDNS pod failure", not "improve monitoring").
</details>
