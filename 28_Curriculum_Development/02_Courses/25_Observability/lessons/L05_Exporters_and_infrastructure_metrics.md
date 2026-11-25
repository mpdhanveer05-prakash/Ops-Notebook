---
id: C25-L05
title: "Exporters and infrastructure metrics"
course: C25
module: C25-M2
lesson_number: 5
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 100
---

## 1. Lesson introduction

Exporters are programs that translate metrics from a system that cannot natively expose Prometheus format into a `/metrics` endpoint. This lesson covers the four most important exporters for a typical infrastructure stack — node_exporter (Linux hosts), windows_exporter (Windows hosts), postgres_exporter, and blackbox_exporter (synthetic probes) — plus the cAdvisor container metrics source. For each exporter you will learn the essential metric families and how to write PromQL queries against them.

## 2. Prerequisites

- C25-L04: PromQL for operators

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Deploy and configure node_exporter, windows_exporter, postgres_exporter, blackbox_exporter, and cAdvisor
2. Write PromQL queries for CPU, memory, disk, and network utilisation from node_exporter
3. Write PromQL queries for PostgreSQL connection pool, query performance, and replication lag
4. Configure blackbox_exporter HTTP and TCP probes and interpret probe results
5. Identify the most important cAdvisor metrics for container resource monitoring

## 4. Conceptual explanation

### node_exporter — Linux host metrics

node_exporter exposes Linux kernel and hardware metrics via `/proc` and `/sys`. Key metric families:

**CPU:**
```promql
# CPU utilisation % per mode
rate(node_cpu_seconds_total[5m])

# Total CPU usage % (all cores, all non-idle modes)
100 - (avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)

# CPU steal time (virtualisation overhead)
rate(node_cpu_seconds_total{mode="steal"}[5m]) * 100
```

**Memory:**
```promql
# Memory used %
100 * (1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)

# Swap usage
node_memory_SwapTotal_bytes - node_memory_SwapFree_bytes
```

**Disk:**
```promql
# Disk space used %
100 - (node_filesystem_avail_bytes{fstype!="tmpfs"} / node_filesystem_size_bytes * 100)

# Disk I/O utilisation % (time busy)
rate(node_disk_io_time_seconds_total[5m]) * 100

# Read/write throughput
rate(node_disk_read_bytes_total[5m])
rate(node_disk_written_bytes_total[5m])
```

**Network:**
```promql
# Network receive/transmit rate
rate(node_network_receive_bytes_total{device!="lo"}[5m])
rate(node_network_transmit_bytes_total{device!="lo"}[5m])

# Packet errors
rate(node_network_receive_errs_total[5m])
rate(node_network_transmit_errs_total[5m])
```

**System:**
```promql
# System load normalised by CPU count
node_load1 / count by(instance) (count by(instance, cpu) (node_cpu_seconds_total))

# Open file descriptors
node_filefd_allocated / node_filefd_maximum

# System uptime
time() - node_boot_time_seconds
```

### windows_exporter — Windows host metrics

windows_exporter is the Windows equivalent of node_exporter. It exposes WMI metrics. Key metric families:

```promql
# CPU utilisation
100 - (avg by(instance) (rate(windows_cpu_time_total{mode="idle"}[5m])) * 100)

# Memory used %
100 * (1 - windows_memory_available_bytes / windows_memory_total_standby_cache_reserve_bytes)

# Disk I/O
rate(windows_disk_read_bytes_total[5m])
rate(windows_disk_write_bytes_total[5m])

# IIS active connections
windows_iis_current_connections

# Windows Service state (1=running)
windows_service_state{state="running"}
```

Enable specific collectors with `--collectors.enabled` flag. Default collectors: cpu, cs, logical_disk, net, os, service, system, textfile.

### postgres_exporter

postgres_exporter connects to PostgreSQL and exposes metrics from system views. Key metric families:

```promql
# Active connections
pg_stat_activity_count{state="active"}

# Max connections limit
pg_settings_max_connections

# Connection pool usage %
pg_stat_activity_count{state="active"} / pg_settings_max_connections * 100

# Database transaction rate
rate(pg_stat_database_xact_commit[5m])
rate(pg_stat_database_xact_rollback[5m])

# Table bloat (dead rows)
pg_stat_user_tables_n_dead_tup

# Cache hit ratio (target >99%)
pg_stat_database_blks_hit / (pg_stat_database_blks_hit + pg_stat_database_blks_read)

# Replication lag (bytes behind primary)
pg_replication_slots_pg_wal_lsn_diff

# Long-running queries (seconds)
time() - pg_stat_activity_query_start{state="active",wait_event_type!="Client"}
```

### blackbox_exporter — synthetic probes

blackbox_exporter probes endpoints from outside using HTTP, TCP, DNS, or ICMP. Run it as a companion to Prometheus.

Configuration (`blackbox.yml`):
```yaml
modules:
  http_2xx:
    prober: http
    timeout: 5s
    http:
      valid_http_versions: ["HTTP/1.1", "HTTP/2.0"]
      valid_status_codes: [200, 201]
      method: GET
      follow_redirects: true
      tls_config:
        insecure_skip_verify: false

  http_post_2xx:
    prober: http
    http:
      method: POST
      valid_status_codes: [200, 201]

  tcp_connect:
    prober: tcp
    timeout: 5s
```

Prometheus scrapes blackbox_exporter with a parameterised target:
```yaml
- job_name: 'blackbox-http'
  metrics_path: /probe
  params:
    module: [http_2xx]
  static_configs:
    - targets:
        - https://brewbase.example.com/health
        - https://brewbase.example.com/api/orders
  relabel_configs:
    - source_labels: [__address__]
      target_label: __param_target
    - source_labels: [__param_target]
      target_label: instance
    - target_label: __address__
      replacement: blackbox-exporter:9115
```

Key blackbox metrics:
```promql
# Is the probe successful? (1=success, 0=failure)
probe_success

# SSL certificate expiry (days)
(probe_ssl_earliest_cert_expiry - time()) / 86400

# HTTP response time
probe_duration_seconds

# DNS resolution time
probe_dns_lookup_time_seconds
```

### cAdvisor — container metrics

cAdvisor runs as a sidecar or DaemonSet and exposes Docker/containerd container metrics.

```promql
# Container CPU usage %
rate(container_cpu_usage_seconds_total{name!=""}[5m]) * 100

# Container memory usage
container_memory_usage_bytes{name!=""}

# Container memory limit
container_spec_memory_limit_bytes{name!=""}

# Memory usage % of limit
container_memory_usage_bytes{name!=""} / container_spec_memory_limit_bytes{name!=""} * 100

# Container restart count
increase(container_start_time_seconds{name!=""}[1h])

# Container network I/O
rate(container_network_receive_bytes_total{name!=""}[5m])
rate(container_network_transmit_bytes_total{name!=""}[5m])
```

## 5. Architecture and working principles

```mermaid
graph TD
    PROM["Prometheus"]
    NE["node-exporter\nLinux host metrics"]
    WE["windows-exporter\nWindows host metrics"]
    PE["postgres-exporter\nDB metrics"]
    BB["blackbox-exporter\nSynthetic probes"]
    CA["cAdvisor\nContainer metrics"]

    PROM -->|"GET /metrics"| NE
    PROM -->|"GET /metrics"| WE
    PROM -->|"GET /metrics"| PE
    PROM -->|"GET /probe?target=..."| BB
    PROM -->|"GET /metrics"| CA

    BB -->|"HTTP probe"| TARGET["External endpoints\n(brewbase.example.com)"]

    style PROM fill:#e65100,color:#fff
    style BB fill:#1565c0,color:#fff
    style TARGET fill:#1b5e20,color:#fff
```

## 6. Real-world engineering examples

**The SSL certificate expiry alert:** A team deployed blackbox_exporter with an alert on `(probe_ssl_earliest_cert_expiry - time()) / 86400 < 14`. Six months later, the alert fired: a certificate on an internal service had expired in 13 days. Without synthetic monitoring, the certificate would have expired unnoticed (the service was internal and not regularly visited by any monitoring tool). The alert gave time to renew without a service outage.

**The postgres cache hit ratio:** A team's PostgreSQL slow query log showed no slow queries, but users reported sluggishness. The `pg_stat_database_blks_hit / (pg_stat_database_blks_hit + pg_stat_database_blks_read)` metric showed 83% cache hit ratio instead of the target >99%. PostgreSQL `shared_buffers` was set to 128MB on a server with 32GB RAM. After increasing to 8GB, cache hit ratio reached 99.4% and latency dropped 40%.

**The stolen CPU in virtualisation:** A VM cluster showed normal CPU utilisation in cAdvisor, but users reported intermittent slowness. `rate(node_cpu_seconds_total{mode="steal"}[5m]) * 100` showed CPU steal consistently above 15% — the host was overcommitted. The metric was not in any existing dashboard. After moving to a dedicated host, steal dropped to near zero and performance stabilised.

## 7. Technical demonstration

```bash
# Deploy the full exporter stack
docker compose -f docker-compose.prometheus.yml up -d

# Check node_exporter metrics
curl -s http://localhost:9100/metrics | grep "^node_cpu_seconds_total" | head -6

# Check postgres_exporter connection
curl -s http://localhost:9187/metrics | grep "pg_up"

# Test blackbox http probe manually
curl -s "http://localhost:9115/probe?target=http://orders-api:8080/health&module=http_2xx" \
  | grep "probe_success"

# Check SSL expiry for a public site
curl -s "http://localhost:9115/probe?target=https://grafana.com&module=http_2xx" \
  | grep "probe_ssl_earliest_cert_expiry"

# cAdvisor: list all running containers by name
curl -s http://localhost:8080/metrics | grep "container_start_time_seconds" \
  | grep 'name="' | grep -v 'name=""' | head -10
```

## 8. Hands-on lab

**Lab C25-LAB05: Wire up all exporters and write the USE dashboard queries**

1. Deploy node-exporter, postgres-exporter, blackbox-exporter, and cAdvisor alongside Prometheus.
2. Write a `blackbox.yml` with an `http_2xx` module and a `tcp_connect` module.
3. Configure Prometheus to probe orders-api `/health` and inventory-api `/health` via blackbox_exporter.
4. Write the USE method queries for the host: Utilisation (CPU, memory, disk), Saturation (load/CPU count, disk I/O queue), Errors (disk errors, network errors).
5. Write a PromQL alert condition: SSL certificate expiry < 14 days.
6. Write a PromQL alert condition: PostgreSQL active connections > 80% of max_connections.

**Success criteria:**
- All exporters show as UP in Prometheus targets
- Blackbox probes return `probe_success=1` for both APIs
- Six USE method queries run successfully
- Two alert conditions evaluated in Prometheus console return a numeric result

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Running node_exporter with no `--path.rootfs` in a container | Reads container's `/proc`, not host `/proc` | Mount `/proc`, `/sys`, `/` and pass `--path.procfs=/host/proc`, etc. |
| blackbox_exporter `__address__` not relabelled | Prometheus scrapes blackbox at the target URL | Always apply the three-step relabelling: `__address__` → `__param_target`, `__param_target` → `instance`, hardcode `__address__` to blackbox service address |
| postgres_exporter missing `pg_stat_statements` | Cannot see query performance metrics | Enable `pg_stat_statements` extension in PostgreSQL |
| cAdvisor producing 100k+ series | Cardinality explosion from container label metadata | Drop unused labels with `metric_relabel_configs`; use `--store_container_labels=false` |
| windows_exporter TCP port not in firewall | Targets show as DOWN | Open TCP 9182 from Prometheus to Windows hosts |

## 10. Best practices

1. **Run node_exporter on the host network** — `network_mode: host` and `pid: host` give accurate process and network metrics; running in a bridge network produces inaccurate data.
2. **Enable textfile collector for custom metrics** — write `.prom` files from scripts or cron jobs to `/var/lib/node_exporter/textfile_collector/`; node_exporter includes them in its output automatically.
3. **Blackbox-probe every external dependency** — DNS, TLS certificate expiry, and HTTP response time for every endpoint you depend on; black-box failures are often the first indicator of an infrastructure change that broke something.
4. **Alert on SSL expiry at 30, 14, and 7 days** — three descending thresholds give progressively louder warnings before certificates expire.
5. **Drop unused cAdvisor labels** — cAdvisor attaches many Docker label values as metric labels; drop all you do not query with `metric_relabel_configs` to control cardinality.

## 11. Knowledge check

1. The `probe_success` metric from blackbox_exporter is 0 when:

   a) The endpoint returns a 404 status code
   b) The probe module's conditions are not met — for `http_2xx`, any HTTP status code not in `valid_status_codes` returns `probe_success=0`; connection refused, DNS failure, SSL error, or timeout also return 0; `probe_success=0` triggers the synthetic probe alert and means users (or automated workflows) cannot reach the endpoint; it does NOT require the application to instrument itself, making it effective even for third-party services
   c) The blackbox_exporter cannot reach Prometheus
   d) The SSL certificate has expired

2. `rate(node_cpu_seconds_total{mode="steal"}[5m]) * 100` measures:

   a) CPU time spent waiting for disk I/O
   b) CPU time that the hypervisor took from this virtual machine to service another VM — steal time is specific to virtualised environments (VMware, KVM, Xen, public cloud VMs); values consistently above 10-15% indicate the physical host is overcommitted; applications appear to have CPU available but the hypervisor is scheduling another VM instead; steal time does not appear on bare-metal systems and cannot be fixed by the guest OS — it requires migrating to a less overcommitted host
   c) CPU time spent in kernel mode
   d) CPU cycles wasted on idle threads

3. The correct blackbox_exporter relabelling sequence (target → module → address) is required because:

   a) Blackbox_exporter uses a non-standard metrics path
   b) Prometheus's default scrape assumes `__address__` is the target to scrape metrics from; for blackbox, the actual metrics come from blackbox_exporter itself, but the target URL is a probe parameter; without relabelling: Prometheus would try to scrape `https://brewbase.example.com/metrics` directly instead of `blackbox-exporter:9115/probe?target=https://brewbase.example.com`; the three relabelling steps set `__param_target` to the probe URL, `instance` to that URL for readability, and `__address__` to the blackbox_exporter address
   c) Blackbox_exporter requires authentication headers
   d) Prometheus cannot scrape HTTPS targets without relabelling

4. The `pg_stat_database_blks_hit / (pg_stat_database_blks_hit + pg_stat_database_blks_read)` ratio measures:

   a) Database read I/O throughput
   b) Buffer cache hit ratio — the fraction of PostgreSQL read requests that were served from shared_buffers (memory) rather than from disk; a ratio below 99% means more than 1% of reads are going to disk, which is expensive; for an OLTP database, this ratio should be above 99%; low values indicate shared_buffers is too small or working set size exceeds available RAM; this metric from postgres_exporter answers the USE question for PostgreSQL buffer pool: utilisation of cache, with low hit ratio representing saturation
   c) The number of committed transactions per second
   d) Connection pool utilisation percentage

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using node_exporter metrics, build a complete USE method table for a Linux host: for each of the five resources (CPU, memory, disk, network, file descriptors), write the PromQL query for Utilisation, Saturation, and Errors. Test each query against your lab node_exporter instance.
2. Configure blackbox_exporter to probe a DNS record using the `dns` prober module. Write the `blackbox.yml` configuration and the Prometheus scrape configuration. What metrics does the DNS probe expose and how would you alert on DNS resolution failure?
3. Using postgres_exporter metrics, write a PromQL expression that shows the number of PostgreSQL transactions rolled back as a percentage of all transactions. What threshold would you set for an alert? Research PostgreSQL's recommendation for acceptable rollback rate and document your reasoning.

## 13. Lesson summary

Exporters translate non-Prometheus metrics sources into the Prometheus scrape format. node_exporter (Linux) and windows_exporter (Windows) provide CPU, memory, disk, and network metrics with the USE method directly applicable. postgres_exporter exposes connection pool, cache hit ratio, transaction rate, and replication lag from PostgreSQL system views. blackbox_exporter probes endpoints from outside using HTTP, TCP, DNS, and ICMP, detecting failures that internal instrumentation misses. cAdvisor exposes container resource metrics alongside application metrics. Cardinality management (dropping unused labels) is critical for cAdvisor.

## 14. Further learning

- [node_exporter — Linux metrics reference](https://github.com/prometheus/node_exporter)
- [windows_exporter — Windows metrics reference](https://github.com/prometheus-community/windows_exporter)
- [postgres_exporter — PostgreSQL metrics](https://github.com/prometheus-community/postgres_exporter)
- [blackbox_exporter — Probe configuration](https://github.com/prometheus/blackbox_exporter)
- [cAdvisor — Container metrics](https://github.com/google/cadvisor)
