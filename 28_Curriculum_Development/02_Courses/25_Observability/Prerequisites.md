# C25 Monitoring and Observability Engineering: Prerequisites

> Draft, 2026-11-11. Lesson IDs from other courses will be linked when those syllabuses are final; until then the owning course is named.

## Required knowledge

| You need to be able to... | Why | Where it is taught |
|---|---|---|
| Use the Linux shell, read files under `/var/log` and `/proc`, inspect processes with `ps`, `top` and `journalctl` | Exporters, log sources and resource metrics all come from the OS | C02 Linux Administration |
| Explain CPU, memory, disk and network saturation and use basic performance tools | The USE method (L01, L05) builds on them | C02 Linux Administration (performance tools) |
| Build images and run multi-container applications with `docker compose` | Modules 1-5 run entirely on Compose | C12 Docker (Compose lessons) |
| Read container logs and inspect container networks | Log collection and scrape targets | C12 Docker |
| Read and edit YAML | Every tool in the course is configured in YAML or a similar syntax | C06 Bash (YAML/JSON primer) |
| Explain HTTP methods, status codes and headers and use `curl` | RED metrics, probes and trace headers | C04 Networking |

## Recommended knowledge

| Helpful knowledge | Used in | Where it is taught |
|---|---|---|
| Kubernetes objects, kind, `kubectl`, Helm | Required for modules 6-7 (L16-L23) | C15 Kubernetes |
| Python basics (functions, packages, HTTP servers) | L02 hand instrumentation, L05 custom exporter | C05 Python |
| Git basics | L08 dashboards as code; keeping your config repository | C09 Git |
| TCP/IP, DNS, TLS basics | Blackbox probes, certificate expiry, OTLP ports | C04 Networking |
| Reading JavaScript or C# | Understanding the Node.js and .NET Brewbase services in L13 | Not required; lesson provides the code |

## Self-assessment (10 questions)

1. Which command shows the logs of the `orders-api` service in a Compose project?
2. A process's memory keeps rising until it is killed. Which kernel mechanism kills it, and where would you see evidence of that?
3. What does HTTP status 503 usually mean, and how is it different from 500?
4. In YAML, what is wrong with this: a key `ports:` followed by `- 8080` on the next line indented with a tab?
5. What does `load average` measure on Linux, roughly?
6. How do two containers on the same Compose network address each other?
7. What is the difference between a process's CPU usage and the CPU time it waits for?
8. Which `curl` option prints only the HTTP status code?
9. Name two places where a containerised application's logs might end up on a Linux host.
10. (Module 6 readiness) What does a Kubernetes Service select, and how?

### Answer key

1. `docker compose logs orders-api` (add `-f` to follow).
2. The kernel OOM killer. Evidence: `dmesg`/`journalctl -k` messages, the container's exit code 137 and `OOMKilled` state.
3. 503 means the service is unavailable, often temporarily (overload, not ready, no healthy backend). 500 is a generic server error inside the application.
4. YAML does not allow tabs for indentation; use spaces.
5. The average number of processes runnable or in uninterruptible wait over 1, 5 and 15 minutes.
6. By service name, resolved through Compose's built-in DNS.
7. Usage is time spent running on a CPU; waiting time (run-queue delay, throttling) is time it wanted a CPU but did not get one.
8. `curl -s -o /dev/null -w '%{http_code}' URL`.
9. The container runtime's log files (for example under `/var/lib/docker/containers/`), journald (with the journald driver), or files written inside the container or a mounted volume.
10. Pods whose labels match the Service's label selector; the matching pod IPs are recorded in EndpointSlices.

**Scoring:** questions 1-9 cover the required knowledge. If you got **fewer than 7 of 1-9** right, take C02 (questions 2, 5, 7, 9) or C12 (questions 1, 6) first, and C04 for questions 3 and 8. If you missed question 10, you can start the course but take C15 before module 6.

## Hardware, software and accounts

- **Hardware:** 16 GB RAM recommended, 8 GB minimum (run one stack at a time), 40 GB free disk, a 64-bit CPU with virtualisation enabled.
- **Software:** Docker Engine or Docker Desktop (or Podman / Rancher Desktop) with Compose v2; Git; a code editor; for modules 6-7, kind, kubectl and Helm. All container images are pulled from public registries; Docker Hub rate limits may apply on shared networks.
- **Accounts:** none required. A GitHub (or GitLab) account is useful for keeping your configuration repository. Commercial free trials (Datadog, New Relic) are optional and never needed for a lab.

## Skip guidance for experienced learners

| If you can already... | You can test out of | How to prove it |
|---|---|---|
| Write PromQL with rates, aggregations and histogram quantiles, and run Prometheus with service discovery | Module 2 lessons L03-L05 (keep L06: the troubleshooting lab and promtool tests are new to most) | Pass the L04 question bank checker and skill validation C25-SV1 |
| Build and provision Grafana dashboards from files | Module 3 L07 | Complete the L08 troubleshooting lab unaided |
| Run Loki with Alloy or an ELK/OpenSearch stack in production | Module 4 L09 and one of L10/L11 | Complete the other lesson's lab |
| Instrument services with OpenTelemetry and run the Collector | Module 5 L12-L13 | Complete the L14 troubleshooting lab unaided |
| Run kube-prometheus-stack in production | Module 6 L16 | Complete L17 and L18 labs |

Everyone should take module 7: cardinality, cost and architecture are where experienced engineers most often have gaps, and they are assessed in C25-SV4.
