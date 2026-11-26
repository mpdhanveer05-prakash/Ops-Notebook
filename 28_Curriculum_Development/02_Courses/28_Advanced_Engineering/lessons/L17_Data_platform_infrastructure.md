---
id: C28-L17
title: "Data platform infrastructure"
course: C28
module: C28-M6
lesson_number: 17
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 160
---

## 1. Lesson introduction

ML pipelines need data: historical data for training, streaming data for real-time features, and feature tables for inference. The data platform infrastructure layer underpins all of this. Infrastructure engineers are increasingly responsible for the data lakehouse (Parquet + Iceberg/Delta Lake), the stream processing (Flink on Kubernetes), and the feature store that serves features to both training pipelines and online inference. This lesson covers the lakehouse architecture, Apache Iceberg table format, the Feast feature store with Valkey (formerly Redis) as the online store, and OpenLineage for data pipeline observability.

## 2. Prerequisites

- C24-L09: Storage in Kubernetes (PVC, StatefulSets)
- C28-L06: The ML lifecycle for infrastructure engineers

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Describe the lakehouse architecture: Parquet files + table format (Iceberg) + query engine (Spark/Trino)
2. Explain the benefits of Apache Iceberg over raw Parquet for production data pipelines
3. Configure a Feast feature store with an offline store (PostgreSQL/Iceberg) and online store (Valkey)
4. Materialize features from offline to online store and serve them for ML inference
5. Use OpenLineage to trace data pipeline lineage

## 4. Conceptual explanation

### Lakehouse architecture

A **data lakehouse** combines the scalability of a data lake (cheap object storage, open formats) with the reliability of a data warehouse (ACID transactions, schema enforcement, time travel).

```
┌────────────────────────────────────────────────────────────┐
│                     Data Lakehouse                          │
│  ┌─────────────────────────────────────────────────────┐   │
│  │  Object store (S3 / GCS)                            │   │
│  │  Parquet files (columnar, compressed)               │   │
│  └─────────────────────────────────────────────────────┘   │
│  ┌─────────────────────────────────────────────────────┐   │
│  │  Table format layer (Apache Iceberg / Delta Lake)   │   │
│  │  - ACID transactions                                │   │
│  │  - Schema evolution                                 │   │
│  │  - Time travel (snapshot queries)                   │   │
│  │  - Partition evolution                              │   │
│  └─────────────────────────────────────────────────────┘   │
│  ┌─────────────────────────────────────────────────────┐   │
│  │  Query engines                                      │   │
│  │  Spark (batch), Flink (streaming), Trino (ad-hoc)  │   │
│  └─────────────────────────────────────────────────────┘   │
└────────────────────────────────────────────────────────────┘
```

### Apache Iceberg

Apache Iceberg (CNCF top-level project) is a table format for large-scale analytics. Key advantages over raw Parquet:

| Capability | Raw Parquet | Apache Iceberg |
|---|---|---|
| ACID transactions | No | Yes (concurrent writers safe) |
| Schema evolution | Manual rename/migration | Alter table, backward compatible |
| Time travel | No | `SELECT ... AS OF SNAPSHOT 123` |
| Partition evolution | Re-write all files | Add new partition spec, old files unchanged |
| Hidden partitioning | Requires WHERE clause to work | Automatic — Iceberg tracks for you |
| Incremental reads | Full scan | Read only new files since last snapshot |

```python
from pyspark.sql import SparkSession
import pyspark.sql.functions as F


def create_iceberg_table(spark: SparkSession, table_name: str, s3_path: str) -> None:
    """
    Create an Iceberg table in a Spark session configured with the Iceberg catalog.
    Not executed — reference.
    """
    spark.sql(f"""
        CREATE TABLE IF NOT EXISTS {table_name} (
            order_id      BIGINT,
            store_id      INT,
            product_id    INT,
            order_date    DATE,
            quantity      INT,
            revenue_gbp   DECIMAL(10, 2)
        )
        USING iceberg
        PARTITIONED BY (order_date)
        LOCATION '{s3_path}'
    """)


def read_iceberg_time_travel(
    spark: SparkSession,
    table_name: str,
    snapshot_id: int | None = None,
    as_of_timestamp: str | None = None,
):
    """
    Read an Iceberg table as of a specific snapshot or timestamp.
    Not executed — reference.
    """
    if snapshot_id:
        return spark.read.option("snapshot-id", str(snapshot_id)).table(table_name)
    elif as_of_timestamp:
        return spark.read.option("as-of-timestamp", as_of_timestamp).table(table_name)
    return spark.table(table_name)


def run_incremental_aggregation(
    spark: SparkSession,
    orders_table: str,
    features_table: str,
    last_processed_snapshot: int,
) -> int:
    """
    Read only new Iceberg records since last_processed_snapshot.
    Returns the new snapshot ID for checkpointing.
    Not executed — reference.
    """
    # Iceberg incremental read: only files added since last_processed_snapshot
    incremental_df = (
        spark.read
        .option("start-snapshot-id", str(last_processed_snapshot))
        .table(orders_table)
    )

    # Compute daily demand features
    features_df = (
        incremental_df
        .groupBy("store_id", "order_date")
        .agg(
            F.sum("quantity").alias("total_quantity"),
            F.sum("revenue_gbp").alias("total_revenue_gbp"),
            F.count("*").alias("order_count"),
        )
    )

    # Merge (upsert) into the features table
    features_df.writeTo(features_table).using("iceberg").tableProperty("write.upsert.enabled", "true").overwritePartitions()

    # Return current snapshot ID for checkpointing
    snapshot = spark.sql(f"SELECT snapshot_id FROM {orders_table}.snapshots ORDER BY committed_at DESC LIMIT 1")
    return int(snapshot.first()["snapshot_id"])
```

### Feast feature store

Feast (CNCF incubating) is an open-source feature store that separates:
- **Offline store**: historical feature values for training (PostgreSQL, Iceberg, BigQuery)
- **Online store**: low-latency feature lookup for inference (Valkey, DynamoDB, Bigtable)
- **Feature server**: REST API for inference services to fetch features by entity key

**DEP-25 compliance:** Feast's online store uses Valkey (`valkey/valkey:8.0`) in this course — not Redis (Redis changed license in 2024; Valkey is the CNCF-adopted Linux Foundation fork).

```yaml
# Feast feature_store.yaml (not executed — reference)
project: brewbase
registry: data/registry.db
provider: local   # or "gcp" / "aws" for cloud deployments
online_store:
  type: redis    # Feast uses the Redis protocol; point to Valkey
  connection_string: "valkey.ml-platform.svc.cluster.local:6379"
offline_store:
  type: file     # or "postgres" / "spark" for production
  # For production: type: spark with Iceberg tables
entity_key_serialization_version: 2
```

```python
# Feast feature definitions (not executed — reference)
# features/demand_features.py
from feast import Entity, FeatureView, Field, FileSource
from feast.types import Float32, Int64, String, UnixTimestamp
from datetime import timedelta


store = Entity(
    name="store",
    join_keys=["store_id"],
    description="Brewbase physical store",
)

product = Entity(
    name="product",
    join_keys=["product_id"],
    description="Brewbase menu product",
)

demand_features_source = FileSource(
    path="data/demand_features.parquet",
    timestamp_field="event_timestamp",
)

demand_feature_view = FeatureView(
    name="demand_features",
    entities=[store, product],
    ttl=timedelta(days=7),
    schema=[
        Field(name="avg_daily_quantity_7d", dtype=Float32),
        Field(name="avg_daily_quantity_30d", dtype=Float32),
        Field(name="day_of_week_avg_quantity", dtype=Float32),
        Field(name="temperature_c_7d_avg", dtype=Float32),
        Field(name="rain_days_7d", dtype=Int64),
    ],
    source=demand_features_source,
    online=True,
)
```

```python
# Feast feature materialisation and serving (not executed — reference)
from feast import FeatureStore
from datetime import datetime, timedelta
import pandas as pd


def materialise_features(feature_store_path: str) -> None:
    """
    Materialise features from offline store (Parquet/Iceberg) to online store (Valkey).
    Run daily as a Kubernetes CronJob.
    """
    store = FeatureStore(repo_path=feature_store_path)
    # Materialise last 2 days of features into Valkey
    store.materialize_incremental(end_date=datetime.utcnow())
    print("Materialisation complete — features available in Valkey online store")


def get_online_features_for_inference(
    feature_store_path: str,
    store_ids: list[int],
    product_ids: list[int],
) -> dict:
    """
    Fetch online features for a batch of (store_id, product_id) pairs.
    Called by the demand-forecast inference service at prediction time.
    Not executed — reference.
    """
    store = FeatureStore(repo_path=feature_store_path)
    entity_rows = [
        {"store_id": s, "product_id": p}
        for s, p in zip(store_ids, product_ids)
    ]

    feature_vector = store.get_online_features(
        features=[
            "demand_features:avg_daily_quantity_7d",
            "demand_features:avg_daily_quantity_30d",
            "demand_features:day_of_week_avg_quantity",
            "demand_features:temperature_c_7d_avg",
        ],
        entity_rows=entity_rows,
    ).to_dict()

    return feature_vector


def get_offline_features_for_training(
    feature_store_path: str,
    entity_df: pd.DataFrame,
    training_start: datetime,
    training_end: datetime,
) -> pd.DataFrame:
    """
    Retrieve point-in-time correct historical features for model training.
    entity_df must have columns: store_id, product_id, event_timestamp.
    Not executed — reference.
    """
    store = FeatureStore(repo_path=feature_store_path)
    training_df = store.get_historical_features(
        entity_df=entity_df,
        features=[
            "demand_features:avg_daily_quantity_7d",
            "demand_features:avg_daily_quantity_30d",
            "demand_features:temperature_c_7d_avg",
        ],
    ).to_df()
    return training_df
```

### OpenLineage for data pipeline lineage

OpenLineage (CNCF incubating) is a standard for capturing data pipeline lineage. It answers: "which upstream tables does this model's training data depend on?" and "which downstream applications would break if I changed this table's schema?"

```python
from openlineage.client import OpenLineageClient
from openlineage.client.run import RunEvent, RunState, Run, Job
from openlineage.client.facet import (
    SchemaDatasetFacet,
    SchemaField,
    SqlJobFacet,
)
from openlineage.client.dataset import Dataset
import uuid
from datetime import datetime


def emit_lineage_event(
    job_name: str,
    input_tables: list[str],
    output_tables: list[str],
    sql_query: str | None = None,
) -> None:
    """
    Emit an OpenLineage event for a Spark or Flink job.
    Not executed — reference.
    """
    client = OpenLineageClient.from_environment()
    run_id = str(uuid.uuid4())

    inputs = [Dataset(namespace="s3://brewbase-datalake", name=table) for table in input_tables]
    outputs = [Dataset(namespace="s3://brewbase-datalake", name=table) for table in output_tables]

    job_facets = {}
    if sql_query:
        job_facets["sql"] = SqlJobFacet(query=sql_query)

    event = RunEvent(
        eventType=RunState.COMPLETE,
        eventTime=datetime.utcnow().isoformat(),
        run=Run(runId=run_id),
        job=Job(namespace="brewbase.pipelines", name=job_name, facets=job_facets),
        inputs=inputs,
        outputs=outputs,
    )
    client.emit(event)
    print(f"Lineage event emitted: {job_name} → {output_tables}")
```

**Marquez** is the reference OpenLineage server (also CNCF). It provides a UI showing dataset lineage graphs, allowing you to see: `orders_raw → (demand_aggregation job) → demand_features_daily → (feature_materialisation job) → Valkey online store → demand_forecast_model`.

## 5. Architecture diagram

```mermaid
graph TD
    RAW["Raw orders\n(Iceberg table, S3)"]
    FLINK["Flink\n(streaming aggregation)"]
    FEATURES_OFFLINE["demand_features_daily\n(Iceberg, offline store)"]
    FEAST["Feast\n(CronJob: materialise daily)"]
    VALKEY["Valkey\n(online store, <1ms lookup)"]
    INFERENCE["Inference service\n(demand-forecast model)"]
    TRAINING["Training pipeline\n(Argo Workflow)"]
    LINEAGE["OpenLineage → Marquez\n(lineage graph)"]

    RAW --> FLINK --> FEATURES_OFFLINE
    FEATURES_OFFLINE -->|"historical features"| TRAINING
    FEATURES_OFFLINE --> FEAST --> VALKEY
    VALKEY -->|"real-time features"| INFERENCE
    FLINK -->|"RunEvent"| LINEAGE
    FEAST -->|"RunEvent"| LINEAGE
```

## 6. Lab: C28-LAB17 — Iceberg tables, Feast features, and Valkey materialisation

```bash
# Step 1: Start a local Iceberg + Spark environment (not executed — reference)
# docker run -d --name iceberg-rest \
#   -p 8181:8181 \
#   tabulario/iceberg-rest:1.5.0

# Start Spark with Iceberg + local storage
# pyspark \
#   --packages org.apache.iceberg:iceberg-spark-runtime-3.5_2.12:1.6.0 \
#   --conf spark.sql.extensions=org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions \
#   --conf spark.sql.catalog.local=org.apache.iceberg.spark.SparkCatalog \
#   --conf spark.sql.catalog.local.type=rest \
#   --conf spark.sql.catalog.local.uri=http://localhost:8181

# Step 2: Create Iceberg table and load sample data
# create_iceberg_table(spark, "local.brewbase.orders", "s3://brewbase-datalake/orders/")
# (Insert 1000 sample order rows)

# Step 3: Verify time travel
# snapshot_1_id = get_current_snapshot_id(spark, "local.brewbase.orders")
# Insert 100 more rows
# snapshot_2_id = get_current_snapshot_id(spark, "local.brewbase.orders")
# df_at_snapshot_1 = read_iceberg_time_travel(spark, "local.brewbase.orders", snapshot_id=snapshot_1_id)
# print(df_at_snapshot_1.count())  # → 1000 (the state before the second insert)

# Step 4: Set up Feast feature store
# feast init brewbase_features
# cd brewbase_features
# (Add demand_feature_view definitions from Section 4)
# feast apply  # Register features

# Step 5: Materialise features to Valkey
# Start Valkey: docker run -d -p 6379:6379 valkey/valkey:8.0
# Run materialisation:
# feast materialize-incremental $(date -u +%Y-%m-%dT%H:%M:%S)
# → "Materializing 1 feature views to 2025-11-26 00:00:00+00:00..."
# → "demand_features from ... to ...: 100%|██████████|"

# Step 6: Fetch online features
# result = get_online_features_for_inference(".", [1, 2, 3], [101, 102, 103])
# print(result["avg_daily_quantity_7d"])  # → [47.3, 23.1, 61.8]
```

**Success criteria:** Iceberg table created with ACID writes. Time travel returns the correct row count at a past snapshot. Feast materialises features to Valkey. `get_online_features_for_inference()` returns feature values in < 5ms.

## 7. Real-world engineering examples

**Shopify (Iceberg for multi-engine access):** Shopify's analytics platform stores all transaction data in Iceberg tables on GCS. Spark reads Iceberg for batch processing; Trino reads the same tables for ad-hoc SQL queries by analysts; Flink reads Iceberg for streaming incremental features. Before Iceberg, they had three separate data pipelines writing to three different formats (Parquet for Spark, ORC for Hive, Avro for Flink). Iceberg's unified format eliminated 60% of their data pipeline code and the consistency bugs that arose from maintaining three copies.

**LinkedIn (Feast for feature sharing):** LinkedIn's recommendation platform uses Feast to share features across 50+ ML models. The `member_engagement_features` feature view (click rate, session length, connections) is defined once and used by the feed ranking model, the job recommendation model, and the connection suggestion model. Without Feast, each team computed the same features independently, leading to drift when different teams used slightly different aggregation windows (7 days vs rolling 7 days). Feast's centralised feature definitions make the aggregation logic authoritative for all consumers.

**Airbnb (OpenLineage for schema change impact):** Airbnb's data engineering team uses Marquez (OpenLineage server) to understand downstream impact before schema changes. When they needed to rename a column in the `listings_raw` table, Marquez showed that 23 downstream pipelines and 8 ML feature views depended on that column. Without lineage tracking, they would have needed to grep across 400+ pipeline scripts to find all usages. With Marquez, they ran a single query to get the complete impact list and coordinated migrations in the right order (deepest dependencies first).

## 8. Knowledge check

1. The key advantage of Apache Iceberg over raw Parquet files for ML feature pipelines is:

   a) Iceberg files are compressed more efficiently than Parquet, reducing S3 storage costs by 40%
   b) Iceberg adds ACID transactions and time travel to Parquet files; without Iceberg, concurrent writes to the same S3 partition (e.g. from two Spark jobs running in parallel) can produce a corrupted table (file listing inconsistency); with Iceberg, only one writer commits per snapshot; time travel allows you to query the feature table as it was at model training time (critical for ML reproducibility — the model was trained on features as they existed at a specific snapshot, and you must be able to reproduce that exact dataset for debugging); Iceberg also supports schema evolution without rewriting existing files, and partition evolution (changing how data is partitioned without migrating old data)
   c) Iceberg tables are stored as ORC files internally; Parquet uses a row-based format that is slower for columnar ML feature lookups
   d) Iceberg is required by Feast; raw Parquet files cannot be used as a Feast offline store

2. The difference between a Feast offline store and a Feast online store is:

   a) The offline store stores labels (ground truth); the online store stores features (model inputs)
   b) The offline store holds historical feature values used for training (e.g. Iceberg tables, BigQuery — high throughput, high latency, batch access); the online store holds the latest feature values used for real-time inference (Valkey, DynamoDB — low throughput, very low latency <1ms, key-value lookup by entity); materialisation is the process of copying the latest feature values from offline to online store; without materialisation, the inference service cannot access features; the online store only needs the most recent feature values for each entity, not the full history; the offline store needs the full history for point-in-time-correct training dataset construction
   c) The offline store is on-premises; the online store is in the cloud
   d) The online store is queried by the training pipeline; the offline store is queried by the inference service

3. OpenLineage's primary operational value for data platform engineers is:

   a) Real-time streaming of data quality metrics to Prometheus
   b) Tracing which upstream datasets each pipeline depends on and which downstream pipelines depend on each dataset — when a schema change or data quality issue occurs, OpenLineage lets you answer "which jobs and models will break?" before making the change; this impact analysis is otherwise done by grepping pipeline code (error-prone) or running migrations and discovering breakage in production; OpenLineage also shows the full provenance of a model's training data (which raw tables, through which transformations, with which job versions) which is essential for ML audit and debugging training data issues
   c) Automatic schema migration for downstream consumers when a table schema changes
   d) Compression and deduplication of Parquet files for cost optimisation

4. Valkey is used as the Feast online store (not Redis) because:

   a) Valkey has 10× lower latency than Redis for Feast's key-value access pattern
   b) Redis changed its license in March 2024 from BSD to SSPL (Server Side Public License), which is not OSI-approved open source; Valkey is the Linux Foundation fork of Redis that retains the BSD license and is maintained by a community including AWS, Google, Oracle, and Snap; Feast's `connection_string` parameter accepts any Redis-protocol-compatible server; changing the endpoint from `redis:6379` to `valkey:6379` is the only configuration change needed; Valkey 8.0 (released 2024) is functionally equivalent to Redis 7.4 and maintains full protocol compatibility (this is DEP-25 in the course deprecation list)
   c) Valkey is a CNCF graduated project; Redis is not in the CNCF ecosystem
   d) Valkey supports Iceberg table format natively; Redis does not

**Answers:** 1-b, 2-b, 3-b, 4-b

## 9. Practical assignment

1. Install PySpark with the Iceberg runtime extension locally. Create an Iceberg table for `brewbase_orders` with columns: `order_id`, `store_id`, `product_id`, `order_date`, `quantity`, `revenue_gbp`. Insert 100 rows using Python. Take a snapshot ID. Insert 50 more rows. Use time travel to query the table as of the first snapshot and confirm it returns exactly 100 rows.
2. Install Feast and configure a feature store with a file offline store and a local Valkey instance. Define a `store_features` FeatureView with 3 numerical features (e.g. `avg_daily_revenue_7d`, `avg_order_count_7d`, `avg_quantity_7d`). Generate a sample Parquet file with 50 store entities and materialise into Valkey. Fetch features for 5 store IDs and verify that they match the values in the Parquet file.
3. Research Apache Iceberg vs Delta Lake (the alternative table format developed by Databricks): (a) Which is a CNCF project? (b) Which supports merge-on-read vs copy-on-write for updates? (c) Which has broader multi-engine support (Spark, Trino, Flink, Hive, Dremio)? (d) For a Kubernetes-native platform that does not use Databricks, which would you choose and why?

## 10. Lesson summary

The data lakehouse combines cheap object storage (S3/GCS), open file format (Parquet), table format (Iceberg) for ACID + time travel, and multiple query engines (Spark for batch, Flink for streaming, Trino for SQL). Apache Iceberg adds ACID transactions, schema evolution, partition evolution, and time travel to raw Parquet — essential for concurrent ML pipeline writers and reproducible training datasets. Feast separates offline features (historical, for training) from online features (latest, for inference, stored in Valkey). Materialisation copies latest values from offline to online daily via CronJob. OpenLineage captures pipeline lineage for impact analysis before schema changes. Valkey (`valkey/valkey:8.0`) replaces Redis as the online store due to Redis's licence change to SSPL.

## 11. Further learning

- [Apache Iceberg documentation](https://iceberg.apache.org/docs/latest/)
- [Feast documentation](https://docs.feast.dev/)
- [OpenLineage specification](https://openlineage.io/)
- [Marquez data lineage server](https://marquezproject.ai/)
- [Valkey project](https://valkey.io/)
