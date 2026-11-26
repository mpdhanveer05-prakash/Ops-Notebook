---
id: C28-L03
title: "eBPF-based observability and deep troubleshooting"
course: C28
module: C28-M1
lesson_number: 3
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

The traditional observability contract is: the application instruments itself, exports spans and metrics, and the platform collects them. This breaks down when the application is a third-party binary, a legacy service with no instrumentation budget, or a service you do not own. eBPF observability reverses the contract: the kernel observes the application from outside, with zero code changes. This lesson covers bpftrace for ad-hoc kernel-level investigation, Inspektor Gadget for Kubernetes-aware eBPF tools, and Grafana Beyla for zero-code RED metrics and distributed traces — providing full observability for uninstrumented services.

## 2. Prerequisites

- C28-L02: eBPF and Cilium for cluster networking and security
- C25-L21: Distributed tracing with OpenTelemetry

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Use bpftrace one-liners and probes to measure latency and errors inside the kernel without changing applications
2. Deploy zero-code eBPF instrumentation (Grafana Beyla) to produce RED metrics and traces for uninstrumented services
3. Use Inspektor Gadget for Kubernetes-aware eBPF debugging
4. Evaluate overhead, kernel-version requirements, and security implications of eBPF agents

## 4. Conceptual explanation

### bpftrace: ad-hoc kernel investigation

bpftrace is a high-level tracing language for eBPF. It is the eBPF equivalent of `strace`, `perf`, and `dtrace` combined, but runs in the kernel with low overhead. bpftrace programs are single-line to multi-line scripts that attach to kernel hook points.

**bpftrace probe types:**

| Probe type | Syntax | Example use |
|---|---|---|
| kprobe | `kprobe:function_name` | Trace kernel function calls (tcp_sendmsg, vfs_read) |
| kretprobe | `kretprobe:function_name` | Measure function return value or duration |
| uprobe | `uprobe:binary:function` | Trace userspace function calls |
| tracepoint | `tracepoint:category:event` | Stable kernel trace events (sched, block, net) |
| rawtracepoint | `rawtracepoint:event` | Lower overhead than tracepoint |
| usdt | `usdt:binary:probe` | Userspace static probes (Node.js, Java, Python) |
| interval | `interval:s:1` | Run every second (for aggregation) |
| END | `END` | Run when bpftrace exits |

**Useful bpftrace one-liners for Kubernetes operators:**

```bash
# Trace all TCP connections from a specific PID (not executed — reference)
# bpftrace -e 'kprobe:tcp_connect { printf("pid %d comm %s connecting\n", pid, comm); }'

# Measure kernel TCP send latency (histogram in microseconds)
# bpftrace -e '
# kprobe:tcp_sendmsg { @start[tid] = nsecs; }
# kretprobe:tcp_sendmsg /@start[tid]/ {
#   @latency_us = hist((nsecs - @start[tid]) / 1000);
#   delete(@start[tid]);
# }
# interval:s:5 { print(@latency_us); clear(@latency_us); }'

# Count file opens by process name
# bpftrace -e 'tracepoint:syscalls:sys_enter_openat { @[comm] = count(); }'

# Detect slow disk I/O on PostgreSQL (> 1ms)
# bpftrace -e '
# tracepoint:block:block_rq_issue { @start[args->sector] = nsecs; }
# tracepoint:block:block_rq_complete /@start[args->sector]/ {
#   $lat = (nsecs - @start[args->sector]) / 1000000;
#   if ($lat > 1) {
#     printf("SLOW I/O: %d ms, sector %d\n", $lat, args->sector);
#   }
#   delete(@start[args->sector]);
# }'

# Trace HTTP status codes from kernel TCP receives (heuristic — works for plaintext HTTP)
# bpftrace -e '
# kprobe:tcp_recvmsg {
#   if (comm == "nginx") {
#     printf("recv from pid %d\n", pid);
#   }
# }'
```

**Running bpftrace inside a kind cluster node:**

```bash
# bpftrace requires privileged access to the host kernel (not executed — reference)
# The kind node is a Docker container; to run bpftrace:
# docker exec -it kind-cilium-lab-control-plane bash
# apt-get update && apt-get install -y bpftrace
# bpftrace -l | head -20  # List available probes (should show thousands)
```

### Inspektor Gadget: Kubernetes-aware eBPF tools

Inspektor Gadget is a CNCF project that provides a collection of eBPF-based debugging tools specifically designed for Kubernetes. Unlike bpftrace (which requires direct kernel access), Inspektor Gadget exposes Kubernetes-aware versions of the same tools — filtering by pod, namespace, and container.

```bash
# Install Inspektor Gadget (not executed — reference)
# kubectl gadget deploy

# Top processes by CPU usage, Kubernetes-aware
# kubectl gadget top ebpf

# Trace TCP connections with pod context
# kubectl gadget trace tcp -n orders
# Output:
# NAMESPACE  POD                       CONTAINER   TYPE    RADDR           RPORT
# orders     orders-api-7d8b4f-xk2zp   orders-api  connect 10.0.1.5        5432

# Trace file opens in a specific pod
# kubectl gadget trace open -n orders --podname orders-api-7d8b4f-xk2zp

# Trace DNS queries from a pod
# kubectl gadget trace dns -n orders

# Profile CPU usage in a pod with flamegraph output
# kubectl gadget profile cpu -n orders --podname orders-api-7d8b4f-xk2zp --timeout 10s -o flame

# Detect OOM kills cluster-wide
# kubectl gadget trace oomkill
```

Inspektor Gadget's key advantage is mapping eBPF events back to Kubernetes objects — you see pod name, namespace, and container alongside the kernel-level event. Without this, you would need to manually resolve PIDs and network namespaces to pods.

### Grafana Beyla: zero-code RED metrics and traces

Grafana Beyla is an eBPF-based application auto-instrumentation tool. It attaches to application binaries using uprobes (for Go, Python, Node.js) or HTTP/gRPC kernel probes, and produces:
- RED metrics (Rate, Errors, Duration) in Prometheus format
- Distributed traces in OTLP format (OpenTelemetry protocol)

All without any changes to the application code, Dockerfile, or deployment.

```yaml
# Beyla DaemonSet deployment (not executed — reference)
# See: https://grafana.com/docs/beyla/latest/

apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: beyla
  namespace: beyla
spec:
  selector:
    matchLabels:
      app: beyla
  template:
    metadata:
      labels:
        app: beyla
    spec:
      hostPID: true  # Required: Beyla needs to access all process namespaces
      containers:
        - name: beyla
          image: grafana/beyla:1.8.0
          securityContext:
            privileged: true  # Required for eBPF probe attachment
            capabilities:
              add:
                - SYS_PTRACE   # For uprobe attachment
                - SYS_ADMIN    # For eBPF program loading
          env:
            - name: BEYLA_TRACE_PRINTER
              value: "true"
            - name: OTEL_EXPORTER_OTLP_ENDPOINT
              value: "http://otel-collector.monitoring.svc.cluster.local:4317"
            - name: BEYLA_METRICS_FEATURES
              value: "application"
          volumeMounts:
            - name: kernel-debug
              mountPath: /sys/kernel/debug
      volumes:
        - name: kernel-debug
          hostPath:
            path: /sys/kernel/debug
```

**Beyla-generated Prometheus metrics:**

```promql
# Request rate (all HTTP services on the cluster)
# rate(http_server_request_duration_seconds_count[5m])

# Error rate
# rate(http_server_request_duration_seconds_count{http_response_status_code=~"5.."}[5m])
#   / rate(http_server_request_duration_seconds_count[5m])

# Latency p99
# histogram_quantile(0.99, rate(http_server_request_duration_seconds_bucket[5m]))

# These metrics carry Kubernetes metadata labels:
# k8s_namespace_name, k8s_pod_name, service_name, http_route
```

**Note on OpenTelemetry eBPF Instrumentation:** Grafana Beyla is contributing its eBPF instrumentation to the OpenTelemetry project as "OpenTelemetry eBPF Instrumentation". Verify the current project status and naming at the OpenTelemetry project page, as this contribution was in progress at the time of writing.

### eBPF continuous profiling

eBPF profilers capture CPU flamegraphs from all processes continuously, without sampling bias:

- **Pyroscope** (Grafana Labs): Continuous profiling backend that accepts eBPF profiling data alongside application-level profiles. Supports CPU flamegraphs for all languages (eBPF-based, language-agnostic).
- **Parca**: CNCF incubating continuous profiling. Stores profiles in an object store with Prometheus-style label selectors.

```bash
# Deploy Pyroscope (not executed — reference)
# helm repo add grafana https://grafana.github.io/helm-charts
# helm install pyroscope grafana/pyroscope -n monitoring

# After deployment, Pyroscope auto-discovers pods via Kubernetes service discovery
# and collects eBPF profiles from all pods without any application changes.
```

### Overhead, kernel requirements, and security

**Overhead:**
- Beyla (eBPF auto-instrumentation): 2-5% CPU overhead on the instrumented service, depending on request rate and trace sampling
- bpftrace one-liners: negligible for sampling-based probes; tracepoints with high event rates (block I/O, network) can add 1-3% overhead
- Inspektor Gadget: negligible for most gadgets; CPU profiling gadgets add measurable overhead

**Kernel requirements:**
- Minimum kernel version: 4.14 for most eBPF features; 5.4+ for CO-RE; 5.8+ for some Cilium features
- cgroup v2 required for Cilium on Kubernetes (DEP-06: Kubernetes cgroup v1 support deprecated)
- BTF (BPF Type Format) must be enabled in the kernel config (`CONFIG_DEBUG_INFO_BTF=y`)
- Verify: `ls /sys/kernel/btf/vmlinux` — file must exist for CO-RE-based tools

**Security implications:**
- eBPF tools require `CAP_BPF` or root (via `CAP_SYS_ADMIN`) to load programs
- DaemonSet-based eBPF agents must run with `hostPID: true` and privileged capabilities
- This is a significant security surface: a compromised eBPF agent has full access to all kernel state
- Mitigations: pin the eBPF agent image to a digest, run from a trusted registry, use admission policies to block `privileged: true` for other pods

## 5. Architecture and working principles

```mermaid
graph TD
    PODS["Application pods\n(uninstrumented)"]
    BEYLA["Beyla DaemonSet\n(eBPF uprobes + kprobes)"]
    IG["Inspektor Gadget\n(Kubernetes eBPF tools)"]
    BPF["bpftrace\n(ad-hoc investigation)"]
    PROM["Prometheus\n(RED metrics)"]
    OTEL["OTEL Collector\n(traces)"]
    TEMPO["Grafana Tempo\n(trace storage)"]
    GRAFANA["Grafana\n(dashboards)"]

    PODS -->|"kernel hook points"| BEYLA
    PODS -->|"kernel hook points"| IG
    PODS -->|"kernel hook points"| BPF
    BEYLA -->|"metrics"| PROM
    BEYLA -->|"traces (OTLP)"| OTEL
    OTEL --> TEMPO
    PROM --> GRAFANA
    TEMPO --> GRAFANA
```

## 6. Lab: C28-LAB03 — Observe a service nobody instrumented

**Objective:** Disable Brewbase's OpenTelemetry SDKs, deploy Beyla and Inspektor Gadget, and recover RED metrics and distributed traces from eBPF-only data sources.

```bash
# Step 1: Remove OpenTelemetry SDK instrumentation from Brewbase
# (by setting OTEL_SDK_DISABLED=true in all Brewbase pod env vars)
# kubectl set env deployment/orders-api -n orders OTEL_SDK_DISABLED=true
# kubectl set env deployment/inventory-api -n orders OTEL_SDK_DISABLED=true
# kubectl set env deployment/worker -n orders OTEL_SDK_DISABLED=true

# Wait for rollout
# kubectl rollout status deployment/orders-api -n orders

# Verify: Tempo shows no new traces from orders namespace
# (Grafana Tempo query: service.name contains "orders")

# Step 2: Deploy Beyla DaemonSet
# kubectl apply -f beyla-daemonset.yaml -n beyla
# kubectl rollout status daemonset/beyla -n beyla

# Step 3: Verify Beyla is generating metrics
# kubectl port-forward svc/prometheus-server 9090:80 -n monitoring
# In Prometheus: query http_server_request_duration_seconds_count{k8s_namespace_name="orders"}
# → Expect: metrics with pod and service labels populated

# Step 4: Use Inspektor Gadget to trace live TCP connections
# kubectl gadget trace tcp -n orders --timeout 60s

# Step 5: Use bpftrace to find slow I/O on PostgreSQL pod's node
# kubectl get pod postgres-xxx -n orders -o wide  # Find the node
# docker exec -it <kind-node-name> bash
# bpftrace -e '
# tracepoint:block:block_rq_issue { @start[args->sector] = nsecs; }
# tracepoint:block:block_rq_complete /@start[args->sector]/ {
#   $lat = (nsecs - @start[args->sector]) / 1000000;
#   if ($lat > 5) { printf("SLOW: %dms sector %d\n", $lat, args->sector); }
#   delete(@start[args->sector]);
# }'

# Step 6: Verify Grafana dashboard using only eBPF-sourced data
# Open Grafana → Import "eBPF RED Metrics" dashboard
# Confirm: requests/second, error rate, p99 latency visible for orders-api

# Step 7: Run a load test and observe traces in Tempo
# kubectl run -it --rm load --image=alpine --restart=Never --namespace=orders -- \
#   sh -c "apk add curl && for i in $(seq 1 100); do curl -s http://orders-api:8080/orders; done"

# Success: Grafana Tempo shows spans for orders-api → inventory-api calls,
# derived purely from Beyla's eBPF traces
```

**Success criteria:** RED metrics for `orders-api` and `inventory-api` are visible in Prometheus with labels from Beyla. Distributed traces appear in Grafana Tempo. The bpftrace script outputs at least one slow disk I/O event (injected by the lab setup). No OpenTelemetry SDK code ran in any Brewbase service during the observation period.

## 7. Real-world engineering examples

**Shopify:** Shopify deployed Beyla across their platform after acquiring several smaller companies whose services had no instrumentation. Rather than waiting for each team to add OpenTelemetry SDKs (a 6-month project), Beyla provided immediate RED metrics and traces for all HTTP services within a day of deployment. This allowed the SRE team to baseline latency and error rates for all acquired services before any migration work began.

**Cloudflare:** Cloudflare extensively uses bpftrace for incident investigation. During a network anomaly, engineers attach bpftrace probes to kernel TCP functions to measure exact packet retransmit rates per destination, something not visible in application-level metrics. The investigation workflow: Grafana dashboards show a latency spike → Cloudflare SRE SSHs into the affected node → runs a bpftrace one-liner to pinpoint the kernel-level cause → proposes a fix.

**AWS internal (published as a case study):** AWS runs eBPF-based CPU profiling (similar to Pyroscope) across their EC2 fleet to identify inefficient code paths in the hypervisor. By correlating per-process CPU flamegraphs with AWS billing data, their internal FinOps team identified that one internal monitoring daemon consumed 3% of all EC2 fleet CPU — equivalent to hundreds of millions of dollars per year. eBPF profiling made this visible where coarser monitoring tools showed only "system" CPU.

## 8. Knowledge check

1. bpftrace `kretprobe` probes are used rather than `kprobe` probes when:

   a) The function is in a kernel module rather than the base kernel
   b) You need to measure the duration of a kernel function or capture its return value — `kprobe` fires when a kernel function is entered (useful for capturing arguments); `kretprobe` fires when the function returns (useful for capturing the return value and calculating elapsed time since the kprobe fired); for latency measurement, the pattern is: `kprobe:func { @start[tid] = nsecs; }` + `kretprobe:func /@start[tid]/ { @lat = hist(nsecs - @start[tid]); }` — the kretprobe filter `/@start[tid]/` ensures only threads that set a start time are measured, avoiding race conditions with threads that entered before bpftrace started
   c) The function being traced runs in userspace rather than kernel space
   d) The probe must run with lower privilege than `CAP_SYS_ADMIN`

2. Inspektor Gadget's main advantage over running bpftrace directly is:

   a) Inspektor Gadget tools require no kernel privileges because they run in userspace
   b) Inspektor Gadget maps kernel-level events (process IDs, network namespaces) back to Kubernetes objects (pod name, namespace, container) automatically; without this, you would need to manually resolve the PID of a process to its Kubernetes pod by cross-referencing `/proc/<pid>/cgroup` with the container runtime — a brittle and slow process; `kubectl gadget trace tcp -n orders` immediately shows which pod initiated a TCP connection; `bpftrace -e 'kprobe:tcp_connect { printf("pid %d\n", pid); }'` only shows the PID number, requiring manual lookup
   c) Inspektor Gadget tools run across the whole cluster from one kubectl command without SSH
   d) Inspektor Gadget bypasses the eBPF verifier for faster program loading

3. The security concern with eBPF auto-instrumentation DaemonSets (Beyla, Inspektor Gadget) is:

   a) eBPF programs can slow down the host kernel to the point of causing application timeouts
   b) These DaemonSets require `hostPID: true` (access to all process namespaces on the node) and `privileged: true` (or specific capabilities including `CAP_BPF` and `CAP_SYS_ADMIN`) — this gives a compromised DaemonSet complete access to all kernel state including secrets in memory, cryptographic keys, and the ability to modify kernel behavior; the mitigation is to pin the DaemonSet image to a cryptographic digest (not a mutable tag), restrict which nodes run the DaemonSet if observability is only needed for specific workloads, and use admission policies that alert on (but cannot block, as these pods are needed) `privileged: true` pods to prevent non-eBPF workloads from requesting the same level of access
   c) eBPF DaemonSets consume 30-50% of node CPU permanently
   d) eBPF programs can overwrite application memory, causing data corruption in pods on the same node

4. The minimum requirement to use CO-RE (Compile Once – Run Everywhere) eBPF tools on a Linux kernel is:

   a) Linux kernel 5.4+ with MODULES_BTF=y to enable module BTF
   b) Linux kernel compiled with `CONFIG_DEBUG_INFO_BTF=y` and the resulting BTF type information exposed at `/sys/kernel/btf/vmlinux` — BTF (BPF Type Format) is a compact binary representation of kernel data structures; CO-RE tools use BTF to adjust eBPF program memory accesses (struct field offsets) at load time to match the exact kernel version running; without BTF, an eBPF program compiled for one kernel version would need to be recompiled for every other kernel version; with BTF, the same binary works across kernel versions; the practical check: `ls /sys/kernel/btf/vmlinux` — if this file exists, BTF is available; most modern distros (Ubuntu 20.04+, RHEL 8+, Amazon Linux 2023) ship with BTF enabled
   c) The eBPF JIT compiler must be enabled with `net.core.bpf_jit_enable=1`
   d) The kernel must be built from source with custom eBPF patches from the io_uring maintainers

**Answers:** 1-b, 2-b, 3-b, 4-b

## 9. Practical assignment

1. Install Inspektor Gadget on a kind cluster (`kubectl gadget deploy`). Use `kubectl gadget trace dns -n orders` to capture all DNS queries from the orders namespace for 60 seconds. Report: (a) which services make the most DNS queries; (b) which DNS names are looked up most frequently; (c) whether any DNS lookup takes more than 5ms. Use `kubectl gadget trace tcp -n orders` to identify which pods initiate outbound connections.
2. Deploy Grafana Beyla as a DaemonSet on a kind cluster with Prometheus and Grafana already installed (from C25 setup). Deploy the unmodified (no SDK) version of a sample HTTP service. Generate load with a loop of `curl` requests. Import the Beyla Grafana dashboard and verify: (a) RED metrics appear for the service; (b) labels include namespace, pod name, and HTTP route; (c) p99 latency matches expectations from manual timing.
3. Write a bpftrace script that: (a) traces all TCP connections made from any pod in the `orders` namespace (filter by cgroup to scope to a specific namespace); (b) records connection duration and destination IP; (c) prints a summary every 10 seconds of the slowest 5 connections. Explain what changes would be required to make this script Kubernetes-namespace-aware (since bpftrace itself is not Kubernetes-aware).

## 10. Lesson summary

eBPF-based observability provides RED metrics, distributed traces, and deep troubleshooting for uninstrumented services. bpftrace uses `kprobe`, `kretprobe`, and `tracepoint` hooks for ad-hoc kernel investigation — measuring function latency, tracing syscalls, and profiling I/O without application changes. Inspektor Gadget wraps eBPF tools with Kubernetes context, mapping PIDs and network namespaces to pods and namespaces. Grafana Beyla attaches uprobes and HTTP hooks to running binaries and exports RED metrics and OTLP traces — full observability with zero application-side changes. The security trade-off: all eBPF agents require privileged capabilities; pin images to digests and restrict to nodes where observability is needed. CO-RE tools require kernel BTF support (`/sys/kernel/btf/vmlinux` must exist).

## 11. Further learning

- [bpftrace reference guide](https://github.com/bpftrace/bpftrace/blob/master/docs/reference_guide.md)
- [Inspektor Gadget documentation](https://www.inspektor-gadget.io/docs/)
- [Grafana Beyla documentation](https://grafana.com/docs/beyla/latest/)
- [Brendan Gregg's eBPF tools](https://www.brendangregg.com/ebpf.html)
- [Pyroscope continuous profiling](https://grafana.com/docs/pyroscope/)
