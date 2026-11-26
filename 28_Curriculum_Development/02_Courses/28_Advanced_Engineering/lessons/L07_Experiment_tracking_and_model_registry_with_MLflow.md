---
id: C28-L07
title: "Experiment tracking and model registry with MLflow"
course: C28
module: C28-M3
lesson_number: 7
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 140
---

## 1. Lesson introduction

Before experiment tracking tools existed, ML teams kept their results in spreadsheets: "run 47 — tried max_depth=8, got MAE=2.4, used dataset v3". Spreadsheets do not store the actual model files, do not capture the full environment, and cannot run comparisons across dozens of parameters programmatically. MLflow replaced the spreadsheet with a structured database of runs, parameters, metrics, and model artefacts. This lesson covers deploying MLflow with a production-grade backend (PostgreSQL + local storage for labs), logging experiments, registering models with aliases (not legacy stages), and operating MLflow as a shared platform service.

## 2. Prerequisites

- C28-L06: The ML lifecycle for infrastructure engineers

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Deploy an MLflow tracking server with a PostgreSQL backend and an artefact store
2. Log parameters, metrics, and models from training runs and compare runs
3. Register model versions and promote them with aliases rather than legacy stages
4. Design access control, backup, and retention for a shared MLflow service

## 4. Conceptual explanation

### MLflow components

**MLflow 3 (current major version)** has four components:

| Component | Purpose | Storage |
|---|---|---|
| Tracking Server | Records runs (parameters, metrics, tags, artefacts) | Backend store (PostgreSQL) + artefact store |
| Model Registry | Versions and aliases for registered models | Backend store (PostgreSQL) |
| Models | Model flavour standard (sklearn, pytorch, transformers, etc.) | Artefact store |
| Deployments | Deploy registered models to serving targets | Varies |

**Backend store vs artefact store:**
- **Backend store**: stores metadata (parameters, metrics, run IDs, timestamps). Must be a database for multi-user use — SQLite for local, PostgreSQL for shared.
- **Artefact store**: stores binary files (model weights, plots, datasets). Can be local filesystem (for labs), S3, GCS, or Azure Blob.

> **Note on MinIO (DEP-55):** The MinIO community edition was archived in 2024. For local labs requiring S3-compatible object storage, use an alternative such as Garage or LocalStack. For production, use AWS S3, GCS, or Azure Blob directly. This lesson uses a local filesystem artefact store for simplicity.

### Deploying MLflow with Docker Compose

```yaml
# docker-compose.yml for MLflow tracking server (not executed — reference)
# (Bitnami images are deprecated — DEP-27; using official images)
services:
  postgres:
    image: postgres:17.0
    environment:
      POSTGRES_DB: mlflow
      POSTGRES_USER: mlflow
      POSTGRES_PASSWORD: mlflow-secret
    volumes:
      - postgres-data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD", "pg_isready", "-U", "mlflow"]
      interval: 5s
      timeout: 3s
      retries: 10

  mlflow:
    image: ghcr.io/mlflow/mlflow:v3.0.0
    ports:
      - "5000:5000"
    environment:
      MLFLOW_BACKEND_STORE_URI: "postgresql://mlflow:mlflow-secret@postgres:5432/mlflow"
      MLFLOW_DEFAULT_ARTIFACT_ROOT: "/mlruns"
    volumes:
      - mlruns:/mlruns
    command: >
      mlflow server
      --host 0.0.0.0
      --port 5000
      --backend-store-uri postgresql://mlflow:mlflow-secret@postgres:5432/mlflow
      --default-artifact-root /mlruns
      --serve-artifacts
    depends_on:
      postgres:
        condition: service_healthy

volumes:
  postgres-data:
  mlruns:
```

### Logging experiments with MLflow

```python
import mlflow
import mlflow.sklearn
from sklearn.ensemble import GradientBoostingRegressor
from sklearn.model_selection import train_test_split
from sklearn.metrics import mean_absolute_error, r2_score
import pandas as pd
import numpy as np

MLFLOW_TRACKING_URI = "http://localhost:5000"
EXPERIMENT_NAME = "brewbase-demand-forecast"

mlflow.set_tracking_uri(MLFLOW_TRACKING_URI)
mlflow.set_experiment(EXPERIMENT_NAME)


def run_experiment(
    dataset_path: str,
    n_estimators: int,
    max_depth: int,
    learning_rate: float,
    run_name: str | None = None,
) -> str:
    """Run one training experiment and return the MLflow run ID."""
    df = pd.read_parquet(dataset_path)
    feature_cols = ["hour", "day_of_week", "temperature_c", "is_raining", "store_id"]
    X = df[feature_cols]
    y = df["drinks_ordered"]

    X_train, X_test, y_train, y_test = train_test_split(X, y, test_size=0.2, random_state=42)

    with mlflow.start_run(run_name=run_name) as run:
        mlflow.log_params({
            "n_estimators": n_estimators,
            "max_depth": max_depth,
            "learning_rate": learning_rate,
        })
        mlflow.set_tags({
            "dataset_version": "v2025-11",
            "author": "brewbase-ml-team",
        })

        model = GradientBoostingRegressor(
            n_estimators=n_estimators,
            max_depth=max_depth,
            learning_rate=learning_rate,
            random_state=42,
        )
        model.fit(X_train, y_train)

        y_pred = model.predict(X_test)
        mae = mean_absolute_error(y_test, y_pred)
        r2 = r2_score(y_test, y_pred)
        mlflow.log_metrics({"mae": mae, "r2": r2, "n_test_samples": len(X_test)})

        # Log the model with the scikit-learn flavour
        mlflow.sklearn.log_model(
            sk_model=model,
            artifact_path="model",
            registered_model_name="brewbase-demand-forecast",
            input_example=X_test.head(3),
            metadata={"feature_columns": feature_cols},
        )

        print(f"Run '{run_name}': MAE={mae:.3f}, R²={r2:.3f}, run_id={run.info.run_id}")
        return run.info.run_id
```

### Comparing runs programmatically

```python
def find_best_run(experiment_name: str) -> dict:
    """Return the run with the lowest MAE in a given experiment."""
    client = mlflow.tracking.MlflowClient(tracking_uri=MLFLOW_TRACKING_URI)

    experiment = client.get_experiment_by_name(experiment_name)
    if not experiment:
        raise ValueError(f"Experiment '{experiment_name}' not found")

    runs = client.search_runs(
        experiment_ids=[experiment.experiment_id],
        order_by=["metrics.mae ASC"],
        max_results=1,
    )

    if not runs:
        raise ValueError("No completed runs found")

    best = runs[0]
    return {
        "run_id": best.info.run_id,
        "run_name": best.info.run_name,
        "mae": best.data.metrics.get("mae"),
        "r2": best.data.metrics.get("r2"),
        "params": best.data.params,
    }
```

### Model Registry and aliases (not legacy stages)

MLflow 3 deprecates the legacy stage model (`Staging`, `Production`, `Archived`) in favour of **aliases** — named pointers to specific model versions that can be freely defined.

```python
def promote_model_to_champion(run_id: str, model_name: str) -> None:
    """
    Set the model from this run as the 'champion' (production-ready) version.
    Uses MLflow 3 aliases instead of legacy stages.
    """
    client = mlflow.tracking.MlflowClient(tracking_uri=MLFLOW_TRACKING_URI)

    # Find the model version registered from this run
    versions = client.search_model_versions(f"name='{model_name}'")
    matching = [v for v in versions if v.run_id == run_id]
    if not matching:
        raise ValueError(f"No model version found for run {run_id}")

    version = matching[0]

    # Set 'champion' alias (replaces legacy 'Production' stage)
    client.set_registered_model_alias(
        name=model_name,
        alias="champion",
        version=version.version,
    )

    # Optional: also set a 'challenger' alias for A/B testing
    # client.set_registered_model_alias(name=model_name, alias="challenger", version=...)

    print(f"Model '{model_name}' version {version.version} set as champion")


def load_champion_model(model_name: str):
    """Load the current champion model from the registry."""
    # Using the alias, not a version number
    model = mlflow.sklearn.load_model(f"models:/{model_name}@champion")
    return model
```

**Legacy stages (deprecated in MLflow 3):**

```python
# DEPRECATED — do not use in new MLflow 3 code
# client.transition_model_version_stage(
#     name="brewbase-demand-forecast",
#     version=3,
#     stage="Production",  # ← deprecated
# )

# Use aliases instead (above)
```

### Operating MLflow as a shared platform service

**Access control:**

MLflow 3 supports basic auth (username/password) built-in. For enterprise, use an identity provider (OIDC/SAML) via a reverse proxy (nginx + OAuth2 Proxy).

```yaml
# MLflow with basic auth enabled (not executed — reference)
# command: >
#   mlflow server
#   --host 0.0.0.0
#   --port 5000
#   --backend-store-uri postgresql://...
#   --default-artifact-root /mlruns
#   --serve-artifacts
#   --app-name basic-auth
```

**Backup:**

```bash
# PostgreSQL backup for MLflow metadata (not executed — reference)
# pg_dump -h localhost -U mlflow -d mlflow | gzip > mlflow-backup-$(date +%Y%m%d).sql.gz

# Artefact store backup (local filesystem)
# tar czf mlruns-backup-$(date +%Y%m%d).tar.gz /mlruns/
```

**Retention policy:**

```python
def delete_old_runs(
    experiment_name: str,
    keep_runs: int = 50,
    keep_registered_models: bool = True,
) -> int:
    """
    Delete runs beyond the most recent keep_runs runs.
    Never deletes runs that have a registered model version.
    Returns the number of runs deleted.
    """
    client = mlflow.tracking.MlflowClient(tracking_uri=MLFLOW_TRACKING_URI)
    experiment = client.get_experiment_by_name(experiment_name)

    runs = client.search_runs(
        experiment_ids=[experiment.experiment_id],
        order_by=["start_time DESC"],
    )

    if len(runs) <= keep_runs:
        return 0

    # Get run IDs that have registered model versions
    registered_run_ids: set[str] = set()
    if keep_registered_models:
        for model in client.search_registered_models():
            for version in client.search_model_versions(f"name='{model.name}'"):
                registered_run_ids.add(version.run_id)

    to_delete = runs[keep_runs:]
    deleted = 0
    for run in to_delete:
        if run.info.run_id not in registered_run_ids:
            client.delete_run(run.info.run_id)
            deleted += 1

    return deleted
```

## 5. Architecture and working principles

```mermaid
graph LR
    TRAIN["Training job\n(Python + mlflow.log_*)"]
    PSQL["PostgreSQL\n(metadata: runs, params, metrics)"]
    ARTIFACTS["Artefact store\n(model weights, plots)"]
    UI["MLflow UI\n(:5000)"]
    API["MLflow API\n(search_runs, load_model)"]
    DEPLOY["Deployment\n(load model @champion alias)"]

    TRAIN -->|"log params/metrics"| PSQL
    TRAIN -->|"log model binary"| ARTIFACTS
    PSQL --> UI
    ARTIFACTS --> UI
    API --> PSQL
    API --> ARTIFACTS
    DEPLOY -->|"models:/name@champion"| API
```

## 6. Lab: C28-LAB07 — A shared MLflow for the forecasting team

**Objective:** Run MLflow with PostgreSQL and a local artefact store, log ten training runs with different parameters, register the best model, and set a "champion" alias.

```bash
# Step 1: Start MLflow with Docker Compose (not executed — reference)
# docker compose up -d
# Wait for MLflow UI: http://localhost:5000

# Step 2: Run 10 training experiments
# python run_experiments.py
# (Calls run_experiment() with 10 different hyperparameter combinations)
# Parameters to vary:
#   n_estimators: [50, 100, 200]
#   max_depth: [3, 5, 7]
#   learning_rate: [0.05, 0.1, 0.2]

# Step 3: Find the best run
# python -c "
# from train import find_best_run
# best = find_best_run('brewbase-demand-forecast')
# print(f'Best run: {best}')
# "

# Step 4: Promote the best run to champion
# python -c "
# from train import promote_model_to_champion
# promote_model_to_champion(run_id='<best-run-id>', model_name='brewbase-demand-forecast')
# "

# Step 5: Verify the alias resolves correctly
# python -c "
# import mlflow.sklearn
# model = mlflow.sklearn.load_model('models:/brewbase-demand-forecast@champion')
# print(f'Model loaded: {type(model).__name__}')
# "

# Step 6: Verify via API
# curl http://localhost:5000/api/2.0/mlflow/registered-models/alias?name=brewbase-demand-forecast&alias=champion
# → Returns: model version number, run_id, creation time
```

**Success criteria:** The MLflow UI shows 10 runs for the `brewbase-demand-forecast` experiment. The champion alias resolves to the model version with the lowest MAE. `mlflow.sklearn.load_model("models:/brewbase-demand-forecast@champion")` returns a fitted model.

## 7. Real-world engineering examples

**Lyft (MLflow in production):** Lyft runs MLflow as a shared platform service with PostgreSQL as the backend store and S3 as the artefact store. They have over 500 experiments tracked across 20+ ML teams. Their MLflow deployment includes SSO via Okta (OAuth2 Proxy + nginx in front of MLflow), automated retention (delete runs older than 90 days that have no registered version), and automated backups of the PostgreSQL database to S3 every 6 hours.

**Shopify (alias-based model promotion):** Shopify migrated from MLflow's legacy stage system (Staging/Production) to aliases after finding that the fixed stage names created confusion: some teams used "Staging" to mean "ready for review", others used it to mean "deployed to staging environment". With aliases, each team defines their own promotion workflow: `challenger`, `champion`, `archived`, or `v2-candidate`. The alias is a pointer, not a fixed state.

**Zomato (experiment comparison):** Zomato's food ETA prediction team runs hyperparameter grid searches that produce 200+ runs per experiment cycle. They use the MLflow Python API's `search_runs()` with `order_by=["metrics.mae ASC"]` to programmatically find the best 5 candidates for A/B testing, rather than manually reviewing the UI. The integration between the MLflow API and their internal A/B testing platform triggers an automatic canary deployment when a new champion is set.

## 8. Knowledge check

1. MLflow 3 uses aliases instead of legacy stages because:

   a) The legacy stage names (Staging, Production, Archived) are too long to store in PostgreSQL efficiently
   b) The legacy stage system had a fixed set of stage names that did not map to every team's workflow; "Staging" meant different things to different teams (deployed to staging environment, under review, waiting for A/B test results); aliases are free-form strings (`champion`, `challenger`, `v2-candidate`, `rollback`) that teams define to match their own promotion process; a model can have multiple aliases simultaneously (`champion` and `stable-fallback`); the alias is a named pointer to a version number, so `models:/name@champion` always resolves to the current champion version without hardcoding a version number; this is equivalent to a DNS CNAME versus an IP address
   c) PostgreSQL cannot store the stage values efficiently at scale
   d) The MLflow community decided to remove stage support to simplify the codebase

2. The separation between MLflow's backend store (PostgreSQL) and artefact store is because:

   a) PostgreSQL cannot store files larger than 1 GB, requiring a separate file store for model weights
   b) Metadata (parameters, metrics, run IDs, timestamps) is small, frequently queried, and benefits from SQL — PostgreSQL's structured data, indexes, and ACID guarantees make it ideal; model files (sklearn models: 10 MB, PyTorch models: 500 MB-7 GB) are large binary blobs that are rarely accessed randomly but benefit from the scalability and durability of object storage (S3, GCS); putting binary blobs in a SQL database wastes database I/O on sequential binary reads that are better served by object storage; the separation also allows independent scaling: the database handles high-frequency queries from dozens of data scientists; the object store handles occasional large file transfers
   c) MLflow requires the two stores to be in different cloud regions for disaster recovery
   d) The artefact store must be a managed cloud service; PostgreSQL is only used for open-source deployments

3. Calling `mlflow.sklearn.log_model()` with `registered_model_name` automatically:

   a) Deploys the model to a Kubernetes Deployment
   b) Creates a new version in the MLflow Model Registry for the named model — this is equivalent to running `client.create_registered_model()` (if the model doesn't exist) and `client.create_model_version()` atomically; the version is linked to the current run, so the full training context (parameters, metrics, tags, run ID) is accessible from the registered model version; the model is stored in the artefact store; calling `mlflow.sklearn.load_model("models:/name@champion")` later fetches the model binary from the artefact store and deserialises it; the registry entry in PostgreSQL holds only the metadata and the artefact path
   c) Sets the model version's stage to "Staging" automatically for review
   d) Creates a Docker container with the model and its dependencies packaged for deployment

4. The recommended approach to set a PostgreSQL-backed MLflow artefact store in production (instead of a local filesystem) is:

   a) Set `MLFLOW_DEFAULT_ARTIFACT_ROOT=postgresql://...` and PostgreSQL handles both metadata and binary storage
   b) Set `--default-artifact-root s3://my-bucket/mlflow-artefacts` (or GCS/Azure equivalent) so MLflow stores binary files in object storage while PostgreSQL stores metadata — this is the production-grade configuration; the tracking server acts as a proxy for artefact uploads and downloads (with `--serve-artifacts` flag), so clients only need to reach the MLflow server, not the object store directly; note that MinIO community edition (DEP-55) was archived in 2024 and should not be used for new deployments; AWS S3, GCS, or Azure Blob are the recommended choices for the artefact store in production
   c) Use NFS shared filesystem as the artefact store with PostgreSQL as the metadata backend
   d) The artefact store must always be on the same host as the PostgreSQL database

**Answers:** 1-b, 2-b, 3-b, 4-b

## 9. Practical assignment

1. Deploy MLflow with Docker Compose using PostgreSQL as the backend store and a local filesystem volume as the artefact store. Verify: (a) the MLflow UI is accessible; (b) `mlflow experiments list` returns the default experiment; (c) a simple `mlflow.log_param("test", 42)` creates a run visible in the UI.
2. Run 10 training experiments using `run_experiment()` with varying hyperparameters. Use `find_best_run()` to identify the run with the lowest MAE. Register the best model with `promote_model_to_champion()`. Load the champion model using the alias (`models:/brewbase-demand-forecast@champion`) and make a prediction on 5 sample data points.
3. Implement the `delete_old_runs()` function and test it by creating 60 runs (each with just a logged parameter — no actual training needed), then calling `delete_old_runs()` with `keep_runs=50`. Verify: (a) exactly 10 runs are deleted; (b) runs with a registered model version are NOT deleted even if they would otherwise be in the deletion set; (c) the total run count is now 50.

## 10. Lesson summary

MLflow has four components: tracking server (runs, params, metrics), model registry (versioned models), model flavours (sklearn, pytorch, etc.), and deployments. Deploy with PostgreSQL as the backend store and S3/GCS/local filesystem as the artefact store. Log experiments with `mlflow.log_params()`, `mlflow.log_metrics()`, and `mlflow.sklearn.log_model()`. Use aliases (`champion`, `challenger`) instead of legacy stages (deprecated in MLflow 3) to promote model versions. Find the best run programmatically with `client.search_runs(order_by=["metrics.mae ASC"])`. Load the champion model at serving time with `mlflow.sklearn.load_model("models:/name@champion")`. For production: add auth (basic auth or SSO), schedule PostgreSQL backups, and implement run retention to prevent unbounded storage growth.

## 11. Further learning

- [MLflow documentation: tracking](https://mlflow.org/docs/latest/tracking.html)
- [MLflow Model Registry](https://mlflow.org/docs/latest/model-registry.html)
- [MLflow 3 changelog (aliases)](https://mlflow.org/docs/latest/what-is-mlflow.html)
- [MLflow with PostgreSQL](https://mlflow.org/docs/latest/tracking/tutorials/remote-server.html)
