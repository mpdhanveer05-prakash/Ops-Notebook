---
id: C25-L11
title: "OpenSearch and the Elastic Stack"
course: C25
module: C25-M4
lesson_number: 11
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 110
---

## 1. Lesson introduction

OpenSearch 2.x/3.x is a full-text search and analytics engine derived from Elasticsearch 7.10. Its inverted index makes it fast for full-text log search and security analytics. This lesson covers OpenSearch concepts (indices, mappings, shards, replicas), ingesting logs from Alloy via the OpenSearch bulk API, writing query DSL queries, and using OpenSearch Dashboards for log investigation. It also covers when to choose OpenSearch over Loki.

## 2. Prerequisites

- C25-L09: Log pipeline concepts
- C25-L10: Loki and Grafana Alloy

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain OpenSearch's inverted index architecture and how it enables full-text search
2. Create and configure an OpenSearch index with an explicit mapping
3. Ingest Brewbase logs into OpenSearch using Alloy's OpenSearch output component
4. Write OpenSearch DSL queries to filter, aggregate, and analyse log data
5. Choose between Loki and OpenSearch for a given use case

## 4. Conceptual explanation

### OpenSearch architecture

OpenSearch is a Java application based on Apache Lucene. It stores data as documents (JSON objects) organised into indices.

**Key concepts:**

**Index:** A collection of documents with a shared mapping. Equivalent to a database table. Example: `brewbase-logs-2026.11`.

**Document:** A single JSON record. Example: one log line. Each document has a `_id`, `_source` (the original JSON), and computed field values.

**Mapping:** Schema definition for the index — which fields exist, their types (`keyword`, `text`, `date`, `long`, `float`). Explicit mappings prevent type inference errors; dynamic mapping (the default) infers types from first values.

**Shard:** A horizontal partition of an index. Each shard is a Lucene index. More shards = more parallelism. Rule of thumb: shards of 20–50 GB are optimal.

**Replica:** A copy of a shard on a different node. Provides read scaling and data redundancy.

**Cluster:** One or more nodes. Each node holds a subset of shards. Single-node clusters are fine for development.

### Inverted index vs Loki's approach

| Feature | OpenSearch (inverted index) | Loki (chunk store + labels) |
|---|---|---|
| Full-text search speed | Fast (term lookup in inverted index) | Slower (decompress and scan chunks) |
| Storage cost | High (index + source) | Low (labels only indexed; chunks compressed) |
| Schema flexibility | Explicit or dynamic mapping | Schemaless (index by label only) |
| Aggregations | Native (bucket, metric, pipeline) | LogQL metric queries |
| Best for | Security analytics, compliance search, free-text | Application logs, Kubernetes, cost-sensitive |

### Index lifecycle management (ILM)

OpenSearch ILM automatically transitions indices through lifecycle phases: hot → warm → cold → delete.

```json
{
  "policy": {
    "phases": {
      "hot": {
        "min_age": "0ms",
        "actions": {
          "rollover": {
            "max_primary_shard_size": "50gb",
            "max_age": "1d"
          }
        }
      },
      "warm": {
        "min_age": "7d",
        "actions": {
          "shrink": {"number_of_shards": 1},
          "forcemerge": {"max_num_segments": 1}
        }
      },
      "delete": {
        "min_age": "30d",
        "actions": {"delete": {}}
      }
    }
  }
}
```

### OpenSearch DSL queries

```json
// Full-text search across all fields
{
  "query": {
    "match": {
      "message": "order created"
    }
  }
}

// Filter by exact field value (use keyword type for exact match)
{
  "query": {
    "term": {
      "service.keyword": "orders-api"
    }
  }
}

// Range filter on timestamp
{
  "query": {
    "range": {
      "@timestamp": {
        "gte": "now-15m",
        "lte": "now"
      }
    }
  }
}

// Compound filter: errors from orders-api in the last 15 minutes
{
  "query": {
    "bool": {
      "must": [
        {"term": {"service.keyword": "orders-api"}},
        {"term": {"level.keyword": "error"}},
        {"range": {"@timestamp": {"gte": "now-15m"}}}
      ]
    }
  }
}

// Aggregation: error count per service
{
  "query": {"term": {"level.keyword": "error"}},
  "aggs": {
    "errors_by_service": {
      "terms": {"field": "service.keyword", "size": 10}
    }
  }
}
```

### Alloy OpenSearch output

```alloy
// Add to alloy/config.alloy to route audit logs to OpenSearch

loki.process "audit_route" {
  forward_to = [otelcol.exporter.opensearch.audit.input]

  stage.match {
    selector = "{service=\"audit\"}"
    action   = "keep"
  }
}

// OpenSearch output via OpenTelemetry collector
otelcol.exporter.opensearch "audit" {
  endpoints = ["http://opensearch:9200"]
  index     = "brewbase-audit-%Y.%m.%d"
}
```

Alternatively, use Fluent Bit with the OpenSearch output plugin (simpler for this use case):

```yaml
# fluent-bit-opensearch.yml
[OUTPUT]
    Name         opensearch
    Match        audit.*
    Host         opensearch
    Port         9200
    Index        brewbase-audit
    Type         _doc
    Logstash_Format On
    Logstash_Prefix brewbase-audit
    Time_Key     @timestamp
    Time_Key_Format %Y-%m-%dT%H:%M:%S.%LZ
    Suppress_Type_Name On
```

### OpenSearch Dashboards

OpenSearch Dashboards (the OpenSearch fork of Kibana) provides:
- **Discover:** Explore documents with query DSL
- **Visualise:** Create charts from aggregations
- **Dashboards:** Combine visualisations
- **Alerting:** Trigger notifications on query results
- **Security Analytics:** SIEM capabilities (threat detection, alert routing)

## 5. Architecture and working principles

```mermaid
graph TD
    ALLOY["Grafana Alloy\n(route: audit logs)"]
    OS["OpenSearch 2.x/3.x\n(inverted index store)"]
    OSD["OpenSearch Dashboards\n(query + visualise)"]
    LOKI["Loki\n(application logs)"]

    ALLOY -->|"audit log stream"| OS
    ALLOY -->|"application logs"| LOKI
    OS --> OSD

    style OS fill:#1565c0,color:#fff
    style ALLOY fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**The compliance audit with OpenSearch:** A SOC 2 audit required proof that only authorised administrators accessed customer PII data during a 12-month period. Logs were stored in OpenSearch with ILM retention set to 2 years. The DSL query took 3 seconds to return all PII access events for the audit period, filtered by endpoint (`/api/admin/users`) and HTTP method (`GET`, `POST`). The result was exported to CSV and provided to auditors. Without a searchable full-text index, the same search over compressed Loki chunks would have taken hours.

**The OpenSearch mapping explosion:** A team used dynamic mappings. A developer added a new field `metadata` as a JSON object with arbitrary nested keys. OpenSearch inferred a unique mapping field for each nested key path. After 2 weeks, the mapping had 15,000 fields. OpenSearch refused new documents with "max total fields [1000] exceeded". Cluster performance degraded. Fix: use explicit mappings; set `dynamic: "strict"` to reject documents with unmapped fields; flatten nested JSON before indexing.

## 7. Technical demonstration

```bash
# Deploy OpenSearch for development
# docker-compose.opensearch.yml
# services:
#   opensearch:
#     image: opensearchproject/opensearch:2.17.0
#     environment:
#       - discovery.type=single-node
#       - plugins.security.disabled=true
#       - OPENSEARCH_JAVA_OPTS=-Xms512m -Xmx512m
#     ports:
#       - "9200:9200"
#   opensearch-dashboards:
#     image: opensearchproject/opensearch-dashboards:2.17.0
#     ports:
#       - "5601:5601"

# Check cluster health
curl -s http://localhost:9200/_cluster/health | python3 -m json.tool

# Create an index with explicit mapping
curl -s -X PUT http://localhost:9200/brewbase-logs-dev \
  -H "Content-Type: application/json" \
  -d '{
    "settings": {
      "number_of_shards": 1,
      "number_of_replicas": 0
    },
    "mappings": {
      "dynamic": "strict",
      "properties": {
        "@timestamp":   {"type": "date"},
        "service":      {"type": "keyword"},
        "level":        {"type": "keyword"},
        "message":      {"type": "text"},
        "trace_id":     {"type": "keyword"},
        "order_id":     {"type": "keyword"},
        "duration_ms":  {"type": "long"}
      }
    }
  }' | python3 -m json.tool

# Ingest a test document
curl -s -X POST http://localhost:9200/brewbase-logs-dev/_doc \
  -H "Content-Type: application/json" \
  -d '{
    "@timestamp": "2026-11-24T10:00:00Z",
    "service": "orders-api",
    "level": "info",
    "message": "order created",
    "trace_id": "abc123",
    "order_id": "ORD-001",
    "duration_ms": 142
  }' | python3 -m json.tool

# Query for recent errors
curl -s -X POST http://localhost:9200/brewbase-logs-dev/_search \
  -H "Content-Type: application/json" \
  -d '{
    "query": {
      "bool": {
        "must": [
          {"term": {"level": "error"}},
          {"range": {"@timestamp": {"gte": "now-1h"}}}
        ]
      }
    },
    "size": 20
  }' | python3 -m json.tool

# Count documents
curl -s http://localhost:9200/brewbase-logs-dev/_count | python3 -m json.tool
```

## 8. Hands-on lab

**Lab C25-LAB11: Deploy OpenSearch and ingest Brewbase audit logs**

1. Deploy OpenSearch 2.x (single-node, security disabled) and OpenSearch Dashboards using Docker Compose.
2. Create an index `brewbase-audit` with an explicit mapping covering the audit log fields (timestamp, service, user_id, action, resource, source_ip, status).
3. Configure Alloy or Fluent Bit to route logs from the `audit` service to OpenSearch and application logs to Loki.
4. Write three DSL queries: (a) all actions by user `usr-9981` in the last 24 hours, (b) all DELETE actions on the orders resource, (c) aggregation of access counts by user (top 10 users).
5. Configure an ILM policy that rolls over after 1 day, moves to warm after 7 days, and deletes after 90 days.
6. Create an OpenSearch Dashboards visualisation showing error count over time grouped by service.

**Success criteria:**
- OpenSearch cluster health is `green` or `yellow`
- Audit documents are visible in the index
- Three DSL queries return results
- ILM policy applied to the index

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Dynamic mapping with arbitrary nested JSON | Mapping explosion; cluster performance degradation | Use `dynamic: "strict"`; flatten nested JSON before indexing |
| Single shard for a large index | No query parallelism; rebalancing is impossible | Plan sharding before data grows; 20–50 GB per shard is optimal |
| No ILM policy | Index grows forever; disk fills | Configure ILM with rollover and delete phases before first document |
| Security plugin enabled without TLS | Connection refused from clients that do not support TLS | For dev, set `plugins.security.disabled=true`; for production, configure TLS and user accounts |
| Mapping `trace_id` as `text` | Full-text analyzed; exact match queries fail | Use `keyword` for exact-match fields (IDs, service names, log levels) |

## 10. Best practices

1. **Use explicit mappings with `dynamic: "strict"`** — reject documents with unmapped fields; prevent mapping explosions from dynamic inference.
2. **Always use ILM** — configure rollover, warm, and delete phases before indexing any production data; retroactive ILM configuration on a full disk is painful.
3. **Separate audit logs into their own index** — different retention (2+ years) and access control requirements from application logs.
4. **Use `keyword` for filter fields, `text` for full-text search** — `service.keyword` for `term` queries; `message` as `text` for `match` queries.
5. **Monitor OpenSearch with Prometheus** — the OpenSearch Prometheus exporter exposes cluster health, JVM heap, indexing rate, and query latency; set alerts for red cluster health and JVM heap above 80%.

## 11. Knowledge check

1. OpenSearch's inverted index stores:

   a) The raw log lines compressed in chunks
   b) A mapping from each unique term (word or token) to the list of documents containing that term — when you index "order created" in the `message` field, the inverted index records: `created → [doc_1, doc_7, doc_42]`, `order → [doc_1, doc_3, doc_42]`; a full-text search for "order" becomes a lookup in this map, returning results in milliseconds; Loki stores log chunks without a term index and scans them at query time, which is cheaper but slower for ad hoc full-text search
   c) The OpenSearch DSL query plan cache
   d) Index metadata (shards, replicas, settings) only

2. The `dynamic: "strict"` mapping setting does what?

   a) Requires all queries to use a strict type system
   b) Causes OpenSearch to reject any document containing a field not defined in the index mapping — without this setting, OpenSearch's dynamic mapping infers a type for each new field it encounters; a JSON object with arbitrary nested keys can create thousands of mapping fields (mapping explosion), consuming memory and degrading cluster performance; `strict` mode prevents this by failing the document ingest with a mapping error rather than accepting an unmapped field
   c) Enables strict consistency for all writes
   d) Prevents index rollover until all segments are merged

3. `term` queries differ from `match` queries in OpenSearch because:

   a) `term` queries are slower than `match` queries
   b) `term` queries perform exact matching against `keyword` fields without text analysis — `{"term": {"service.keyword": "orders-api"}}` returns only documents where `service` is exactly `orders-api`; `match` queries apply the field's text analyzer (tokenisation, lowercase, stemming) before searching, making them suitable for full-text natural language search on `text` fields; using a `term` query on a `text` field (which is analyzed) returns no results because the analyzed form is stored differently from the original value
   c) `match` queries can only search one document at a time
   d) `term` queries require ILM to be configured

4. Loki is preferred over OpenSearch for Kubernetes application logs because:

   a) OpenSearch does not support Kubernetes log formats
   b) Kubernetes application logs are high-volume but rarely need fast full-text search — they are primarily queried by time range and label (namespace, service, pod) with occasional full-text filter; Loki's label-only index is significantly cheaper to store and maintain than OpenSearch's inverted index; Loki integrates natively with Grafana's unified observability (metrics-logs-traces correlation) and uses the same label model as Prometheus; OpenSearch's strengths (fast full-text search, rich aggregations, security analytics) are more valuable for compliance audit logs and security event investigation
   c) Loki is faster for all query types than OpenSearch
   d) OpenSearch cannot be deployed on Kubernetes

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using OpenSearch's bulk API, write a Python script that reads Brewbase log lines from stdin (JSON, one per line) and POSTs them to OpenSearch in batches of 500 using the `_bulk` endpoint. Handle batch errors and report the number of successful and failed documents. Test it against the development OpenSearch instance.
2. OpenSearch Security Analytics provides built-in detection rules for common attack patterns (brute force, privilege escalation, data exfiltration). Research the Security Analytics feature. Write a sample detection rule that fires when more than 10 failed login attempts (HTTP 401) occur from the same IP within 5 minutes. What data fields does this rule require in the ingested logs?
3. Compare the query performance for finding all log lines containing "inventory not found" over the last 24 hours in Loki versus OpenSearch. Document the query in each language (LogQL and DSL), the time each query takes against your lab instances (or estimated time based on each system's search approach), and the cost per query in terms of data scanned.

## 13. Lesson summary

OpenSearch's inverted index enables fast full-text search and aggregations — ideal for compliance audit logs and security analytics. Loki's label-only index is cheaper for high-volume application logs that are queried by label rather than by content. Use explicit mappings with `dynamic: "strict"` to prevent mapping explosions. Configure ILM before indexing production data. Alloy or Fluent Bit can route audit logs to OpenSearch while sending application logs to Loki from the same pipeline. OpenSearch Dashboards provides Discover, Visualise, and Security Analytics functionality.

## 14. Further learning

- [OpenSearch documentation](https://opensearch.org/docs/latest/)
- [OpenSearch index lifecycle management](https://opensearch.org/docs/latest/im-plugin/ism/index/)
- [OpenSearch DSL query reference](https://opensearch.org/docs/latest/query-dsl/)
- [Loki vs Elasticsearch comparison](https://grafana.com/blog/2020/12/01/the-concise-guide-to-loki/)
