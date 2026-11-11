# C22 Site Reliability Engineering: Prerequisites

> Draft, 2026-11-11. C25 lesson IDs are final in its draft syllabus; other courses are named until their lesson IDs are linked.

## Required knowledge

| You need to be able to... | Why | Where it is taught |
|---|---|---|
| Deploy and debug workloads on Kubernetes (Deployments, Services, probes, Helm, `kubectl describe/logs/events`) | Every lab runs Brewbase on kind | C15 Kubernetes |
| Write PromQL for rates, error ratios and histogram percentiles | SLIs and burn-rate alerts are PromQL | C25-L04 PromQL for operators |
| Write alerting rules, Alertmanager routes and promtool tests | C22 decides alert policy and assumes the mechanics | C25-L06 Recording rules, alerting rules and Alertmanager |
| Build and read Grafana dashboards | SLO and incident dashboards | C25-L07 Dashboards that answer questions |
| Query logs with LogQL and follow a trace to a slow span | Troubleshooting and incident labs | C25-L10, C25-L15 |
| Diagnose OOM kills, throttling and readiness failures from telemetry | Assumed in C22-L09 onwards | C25-L18 Investigating Kubernetes workload failures |

## Recommended knowledge

| Helpful knowledge | Used in | Where it is taught |
|---|---|---|
| Python scripting, pandas basics, calling HTTP APIs | L02 toil audit, L04 SLO maths, L16 capacity model, L21 remediation service | C05 Python |
| Deployment strategies (canary, blue-green, rollback) | L13 release safety | C11 CI/CD; C15 (Argo Rollouts) |
| Linux performance tools (`top`, `vmstat`, `iostat`, `ss`) | L09 and L14 when telemetry is missing | C02 Linux Administration |
| RTO/RPO and DR strategies | L17 DR testing | C16 Cloud Fundamentals |
| Distributed-systems failure modes and back-of-the-envelope estimates | L12 PRR, L20 NALSD | C26 Distributed Systems |
| DORA metrics and DevOps culture | L01 | C10 DevOps Fundamentals |

## Self-assessment (10 questions)

1. A pod shows `CrashLoopBackOff`. Name two commands you would run first and what each tells you.
2. Write a PromQL expression for the five-minute error ratio of `http_requests_total` where `code` starts with 5.
3. Why is `rate()` used on counters instead of reading the raw value?
4. What does the `for:` clause in an alerting rule do?
5. An Alertmanager route has `group_by: [alertname]`. What happens when the same alert fires for ten pods?
6. How do you get the 95th-percentile latency from a Prometheus histogram?
7. A container is killed with exit code 137. What is the likely cause and which metric would show it coming?
8. In a trace, what does a long gap between a parent span and its child's start suggest?
9. What is the difference between a liveness and a readiness probe?
10. 99.9% availability over 30 days allows how many minutes of downtime, roughly?

### Answer key

1. `kubectl logs <pod> --previous` (why the last run died) and `kubectl describe pod <pod>` (events, exit code, restarts, probe failures).
2. `sum(rate(http_requests_total{code=~"5.."}[5m])) / sum(rate(http_requests_total[5m]))`.
3. Counters only go up (and reset on restart); `rate()` gives a per-second increase and handles resets.
4. The condition must stay true for that duration before the alert moves from pending to firing.
5. The ten alerts are grouped into one notification for that alert name.
6. `histogram_quantile(0.95, sum by (le) (rate(<metric>_bucket[5m])))`.
7. OOM kill (128 + SIGKILL 9). `container_memory_working_set_bytes` approaching the memory limit.
8. Time spent before the call was made: queueing, waiting for a connection or lock, or untraced work in the parent.
9. A failing liveness probe restarts the container; a failing readiness probe removes the pod from Service endpoints without restarting it.
10. About 43 minutes (0.1% of 43,200 minutes is 43.2).

**Scoring:** questions 1, 7 and 9 test C15; questions 2-6 and 8 test C25; question 10 is a preview of module 2 (do not worry if you missed it). If you got **fewer than 7 of questions 1-9** right, complete the missing course first: C15 for 1, 7 and 9; C25 (lessons L04, L06, L15, L18) for 2-6 and 8.

## Hardware, software and accounts

- **Hardware:** 16 GB RAM strongly recommended; 8 GB machines can run most labs with a single-node kind cluster and a reduced observability stack (documented per lab), but not the game day. 40 GB free disk.
- **Software:** Docker with Compose v2, kind, kubectl, Helm, Grafana k6, Python 3 with a notebook tool, Git. Chaos Mesh, Velero, Argo Rollouts and Sloth/Pyrra are installed during labs.
- **Accounts:** none required. No paging or incident-management subscription is needed.
- **People:** incident simulations (L08, L10, L19) are best in a group of three to five. Solo variants with scripted roles are provided.

## Skip guidance for experienced learners

| If you already... | You can test out of | How to prove it |
|---|---|---|
| Run SLOs with error-budget policies in production | Module 2 lessons L04-L05 (keep L03; its troubleshooting lab catches common SLI mistakes) | Pass skill validation C22-SV1 |
| Have designed burn-rate alerting | C22-L06 | Fix the L06 lab unaided and match calculated detection times |
| Have served as incident commander on real incidents | C22-L08 (keep L09-L11) | Pass C22-SV3 |
| Run regular load tests and capacity reviews | Module 6 L15-L16 | Submit the capacity-plan half of C22-SV4 |
| Run DR tests and chaos experiments | C22-L17, C22-L18 (keep the game day, L19) | Complete the L17 lab with measured RTO/RPO |

Modules 4 (incidents) and 8 (SRE at scale) are worth taking even for experienced engineers: they are the most interview-relevant and the most practice-dependent.
