---
id: C28-L06
title: "The ML lifecycle for infrastructure engineers"
course: C28
module: C28-M3
lesson_number: 6
status: draft
validated_on: null
level: advanced
type: mixed
estimated_minutes: 110
---

## 1. Lesson introduction

Machine learning systems are software systems that also have data systems embedded inside them. When a recommendation model starts predicting wrong, the bug may be in the code — or it may be in last month's training data, or in the way features were computed, or in the model's hyperparameters. The root cause is not visible in application logs alone. Infrastructure engineers working with ML systems need to understand the ML lifecycle as a data engineering and deployment engineering problem: where does data go, what artefacts are produced, how is a model packaged, and what does "deploying a model" actually mean. This lesson maps the ML lifecycle to the infrastructure concepts you already know.

## 2. Prerequisites

- C05-L17: Python containers and packaging

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Describe each stage of the ML lifecycle and the infrastructure and artefacts it needs
2. Explain how ML systems differ from conventional software (data dependence, non-determinism, silent degradation)
3. Map DevOps practices onto MLOps and identify where they do not transfer directly
4. Train, evaluate, and package a small model reproducibly in a container

## 4. Conceptual explanation

### The ML lifecycle stages

```
Data collection → Data preparation → Feature engineering → Training
      → Evaluation → Registration → Deployment → Monitoring → Retraining
```

| Stage | Infrastructure needed | Key artefact |
|---|---|---|
| Data collection | S3/GCS/ADLS, Kafka, batch pipelines | Raw dataset (CSV, Parquet, images) |
| Data preparation | Spark/Dask/pandas job, data validation | Clean dataset, data quality report |
| Feature engineering | Feature store (offline), pipeline DAG | Feature dataset, feature definitions |
| Training | Compute (CPU/GPU), MLflow tracking server | Model weights + metadata |
| Evaluation | Same compute, test dataset | Metrics (accuracy, F1, RMSE) |
| Registration | MLflow Model Registry | Model version (versioned + tagged) |
| Deployment | Model server (KServe, vLLM, Triton) | Running inference endpoint |
| Monitoring | Prometheus, Evidently, feature drift alerts | Drift reports, quality metrics |
| Retraining | Trigger (schedule or drift alert), pipeline | New model version in registry |

### How ML systems differ from conventional software

**1. Data dependence:** A web service's behaviour is determined by its code. An ML model's behaviour is determined by its code AND its training data AND its hyperparameters. Changing any of these three inputs without tracking the change makes the model's behaviour opaque.

**2. Non-determinism:** ML training involves random initialisation, random data shuffling, and (for GPUs) non-deterministic floating-point operations. Two training runs with the same code and data may produce models with slightly different behaviour. Reproducibility requires pinning random seeds, library versions, and sometimes hardware configuration.

**3. Silent degradation:** A bug in a web service usually causes an error or exception. A degraded ML model usually continues to respond — but its answers become less accurate over time. This is "silent degradation": the system is "working" (no errors, no crashes) but producing increasingly wrong outputs. Without dedicated model monitoring, this goes undetected until a business impact (fewer conversions, more complaints) surfaces.

**4. Training-serving skew:** The model is trained on historical data processed in a specific way. At serving time, the same features must be computed the same way from live data. Any divergence between training-time and serving-time feature computation causes prediction errors that are invisible in code review.

### Mapping DevOps to MLOps

| DevOps concept | MLOps equivalent | Key difference |
|---|---|---|
| Source code version control | Code + data + model versioning | Models are large binary blobs, not text files |
| CI/CD pipeline | CT/CD (Continuous Training + Continuous Deployment) | Retraining is triggered by data drift, not code push |
| Unit tests | Model evaluation on test set | Accuracy metrics, not assertion failures |
| Integration tests | Shadow deployment, A/B test | Statistical significance, not functional correctness |
| Rollback | Model version rollback | Rolling back training data is not always possible |
| Monitoring | Model monitoring (drift, quality) | Monitors data distributions, not just latency |
| Deployment artefact | Docker image | Model weights + environment (PyTorch, scikit-learn) |

**MLOps maturity levels:**

| Level | Description |
|---|---|
| Level 0 | Manual: data scientist trains model in notebook, hands off a `.pkl` file to ops |
| Level 1 | Automated training pipeline: code + data → model in a reproducible pipeline |
| Level 2 | Automated training + deployment: pipeline → model registry → automatic deployment |
| Level 3 | Automated retraining: monitoring triggers → retraining pipeline → deployment |

Most organisations reaching Level 1 is a substantial achievement. Level 3 is rare and typically not needed for most use cases.

### Reproducible training in a container

```dockerfile
# Dockerfile for reproducible scikit-learn training (not executed — reference)
FROM python:3.12-slim

WORKDIR /app

# Pin all dependencies for reproducibility
COPY requirements-train.txt .
RUN pip install --no-cache-dir -r requirements-train.txt

COPY . .

# Entry point: train and save the model
CMD ["python", "train.py"]
```

```text
# requirements-train.txt (all versions pinned)
scikit-learn==1.5.2
pandas==2.2.3
numpy==2.1.1
mlflow==3.0.0
joblib==1.4.2
```

```python
# train.py: reproducible demand forecast model (not executed — reference)
import os
import random
import numpy as np
import pandas as pd
from sklearn.ensemble import GradientBoostingRegressor
from sklearn.model_selection import train_test_split
from sklearn.metrics import mean_absolute_error, r2_score
import mlflow
import mlflow.sklearn
import joblib

RANDOM_SEED = 42

def set_seeds(seed: int) -> None:
    """Pin all random seeds for reproducibility."""
    random.seed(seed)
    np.random.seed(seed)
    os.environ["PYTHONHASHSEED"] = str(seed)

def load_dataset(path: str) -> tuple[pd.DataFrame, pd.Series]:
    """Load Brewbase demand forecast dataset."""
    df = pd.read_parquet(path)

    # Features: hour of day, day of week, weather (temperature, rain), store ID
    feature_cols = ["hour", "day_of_week", "temperature_c", "is_raining", "store_id"]
    target_col = "drinks_ordered"

    return df[feature_cols], df[target_col]

def train_model(
    dataset_path: str,
    n_estimators: int = 100,
    max_depth: int = 5,
    learning_rate: float = 0.1,
) -> dict:
    """Train a demand forecast model and log it to MLflow."""
    set_seeds(RANDOM_SEED)

    X, y = load_dataset(dataset_path)
    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.2, random_state=RANDOM_SEED
    )

    with mlflow.start_run():
        # Log hyperparameters
        mlflow.log_params({
            "n_estimators": n_estimators,
            "max_depth": max_depth,
            "learning_rate": learning_rate,
            "random_seed": RANDOM_SEED,
            "dataset_path": dataset_path,
        })

        # Train
        model = GradientBoostingRegressor(
            n_estimators=n_estimators,
            max_depth=max_depth,
            learning_rate=learning_rate,
            random_state=RANDOM_SEED,
        )
        model.fit(X_train, y_train)

        # Evaluate
        y_pred = model.predict(X_test)
        mae = mean_absolute_error(y_test, y_pred)
        r2 = r2_score(y_test, y_pred)

        mlflow.log_metrics({"mae": mae, "r2": r2})

        # Log the model
        mlflow.sklearn.log_model(
            model,
            artifact_path="demand-forecast-model",
            registered_model_name="brewbase-demand-forecast",
        )

        print(f"MAE: {mae:.3f}, R²: {r2:.3f}")

        return {
            "mae": mae,
            "r2": r2,
            "run_id": mlflow.active_run().info.run_id,
        }

if __name__ == "__main__":
    train_model(
        dataset_path=os.environ.get("DATASET_PATH", "data/brewbase-demand-2025.parquet")
    )
```

**Verifying reproducibility:**

```bash
# Run training twice with the same container (not executed — reference)
# docker build -t brewbase-train:v1 .

# Run 1
# docker run -v $(pwd)/data:/app/data -e DATASET_PATH=/app/data/brewbase-demand-2025.parquet \
#   brewbase-train:v1
# → Run 1 MAE: 2.341, R²: 0.887, MLflow run ID: abc123

# Run 2 (identical parameters)
# docker run -v $(pwd)/data:/app/data -e DATASET_PATH=/app/data/brewbase-demand-2025.parquet \
#   brewbase-train:v1
# → Run 2 MAE: 2.341, R²: 0.887, MLflow run ID: def456

# Both runs produce identical MAE and R² → reproducible ✓
# (Small floating-point differences are acceptable; identical to 3 decimal places is a reasonable standard)
```

### Market picture for MLOps

MLOps roles represent a small but growing segment of job postings:
- India: approximately 5-7% of DevOps/cloud job postings mention MLOps or ML infrastructure
- International (US/UK/EU): approximately 9-12%
- Fastest growth: at AI-first companies (OpenAI-adjacent tooling companies, AI startups)
- Most common requirement: Kubernetes + Python + MLflow (or Kubeflow)

**What matters most for an infrastructure engineer entering MLOps:**
1. The ML lifecycle — what each stage produces and needs (this lesson)
2. MLflow for experiment tracking and model registry (C28-L07)
3. Kubernetes-based training jobs (C28-L08)
4. Model serving (C28-L09, C28-L10)

The statistical ML knowledge (model selection, training algorithms, evaluation metrics) is owned by data scientists; infrastructure engineers need to understand what these mean operationally, not how to derive them from first principles.

## 5. Architecture and working principles

```mermaid
graph LR
    DATA["Training data\n(S3 Parquet)"]
    TRAIN["Training container\n(pinned dependencies)"]
    MLFLOW["MLflow tracking\n(params, metrics, model)"]
    REGISTRY["MLflow Registry\n(versioned model)"]
    SERVING["Model server\n(KServe/vLLM)"]
    MONITOR["Model monitoring\n(Evidently)"]
    RETRAIN["Retraining trigger\n(drift alert or schedule)"]

    DATA --> TRAIN
    TRAIN --> MLFLOW
    MLFLOW --> REGISTRY
    REGISTRY --> SERVING
    SERVING --> MONITOR
    MONITOR -->|"drift detected"| RETRAIN
    RETRAIN --> TRAIN
```

## 6. Lab: C28-LAB06 — Train Brewbase's demand-forecast model in a container

**Objective:** Train a scikit-learn demand forecast model inside a pinned container, run it twice, and verify reproducibility.

```bash
# Step 1: Generate sample Brewbase demand dataset (not executed — reference)
# python generate_dataset.py --output data/brewbase-demand-2025.parquet
# → Generates 10,000 rows with columns: hour, day_of_week, temperature_c, is_raining, store_id, drinks_ordered

# Step 2: Build the training container
# docker build -t brewbase-train:v1 -f Dockerfile .

# Step 3: Start a local MLflow tracking server
# mlflow server --backend-store-uri sqlite:///mlflow.db --default-artifact-root ./mlruns --port 5000 &
# → MLflow UI available at http://localhost:5000

# Step 4: Run training (run 1)
# docker run \
#   -e MLFLOW_TRACKING_URI=http://host.docker.internal:5000 \
#   -e DATASET_PATH=/app/data/brewbase-demand-2025.parquet \
#   -v $(pwd)/data:/app/data \
#   brewbase-train:v1

# Step 5: Run training (run 2 — same parameters)
# docker run \
#   -e MLFLOW_TRACKING_URI=http://host.docker.internal:5000 \
#   -e DATASET_PATH=/app/data/brewbase-demand-2025.parquet \
#   -v $(pwd)/data:/app/data \
#   brewbase-train:v1

# Step 6: Compare runs in MLflow UI
# → Open http://localhost:5000
# → Compare the two runs: parameters, metrics, and the logged model artifact
# → Verify MAE and R² are identical (or within floating-point tolerance)

# Step 7: Check the registered model
# mlflow models list --name brewbase-demand-forecast
# → Should show 2 versions (one per run)
```

**Success criteria:** Both training runs produce identical MAE (within 0.001) and R² (within 0.001). Both model versions appear in the MLflow Registry. The model artefact can be loaded with `mlflow.sklearn.load_model()`.

## 7. Real-world engineering examples

**Spotify's recommendation models:** Spotify runs hundreds of models in production — playlist recommendations, podcast suggestions, artist radios. Their MLOps maturity is Level 3 (automated retraining). When their listening-behaviour drift detection fires (indicating user preferences have shifted), it automatically triggers a retraining pipeline that produces a new model version, evaluates it against an online holdout set, and promotes it to production — all without human intervention. The infrastructure running this is Kubernetes (Argo Workflows) + their internal feature platform.

**Zomato (Indian food delivery, public case study):** Zomato's ETA prediction model (delivery time estimates) degrades during festivals and weather events — the training data for a normal Tuesday does not cover a Diwali-evening rain. Their infrastructure team built a "feature freshness monitor" that detects when real-time features (restaurant prep time, driver availability) diverge from their training distribution and flags the model for manual review. This is Level 1-2 MLOps: automated detection, manual decision.

**A caution on MLOps maturity:** Most companies claiming Level 3 MLOps have implemented it for one or two specific models, not across all models. For most infrastructure engineers, the most valuable skill is building a reproducible Level 1 training pipeline — getting the same model from the same data reliably, with no "works on my laptop" problems. Level 2 and 3 are aspirational targets, not baseline requirements.

## 8. Knowledge check

1. Training-serving skew in an ML system means:

   a) The model is trained faster on GPUs but served slowly on CPUs
   b) Features are computed differently at training time versus serving time, causing the model to receive inputs during serving that do not match the statistical distribution it was trained on — for example, a feature "time since last order" is computed in hours during training but in seconds at serving, causing the feature to be 3600× larger than expected; the model's behaviour on this feature is then wildly wrong; this is a silent failure — the model continues to respond, but its predictions are degraded; detecting skew requires comparing the distribution of feature values seen at serving time against the training set, using tools like Evidently
   c) The model server uses a different version of Python than the training environment
   d) The model was trained on US data but is now being served to Indian users

2. ML models "degrade silently" in a way that conventional web services do not because:

   a) ML models do not log errors to stdout, making debugging impossible without special tools
   b) When an ML model's accuracy degrades (due to data drift, label shift, or concept drift), the model continues to return responses with no errors, exceptions, or HTTP 5xx status codes — a user sees an answer, not an error; the degradation is only observable by comparing the model's predictions to ground truth labels (which may take days or weeks to arrive, as in demand forecasting) or by monitoring statistical properties of inputs and outputs; a web service with a code bug typically fails with an error immediately; an ML model with a data problem fails silently for weeks; this is why model monitoring (C28-L16) requires dedicated tools beyond standard Prometheus/Grafana monitoring
   c) ML model containers do not support health check probes
   d) The model's accuracy is a business metric, not a technical metric, so it cannot be measured automatically

3. The key reproducibility requirements for ML training are:

   a) Using the same cloud provider region and GPU model for every training run
   b) Pinning random seeds in all libraries (Python `random`, NumPy, ML framework), pinning all dependency versions (requirements.txt with exact versions), and using the same dataset version — these three control the sources of non-determinism in a training run; if any of these are unpinned, two training runs with the "same" code will produce models with different behaviour; this is why ML training containers pin all dependencies to exact versions (not `scikit-learn>=1.5` but `scikit-learn==1.5.2`) and explicitly set `random_state=RANDOM_SEED` on all operations that accept a random seed; note: GPU training with floating-point operations may still have minor numerical differences across runs even with seeds pinned — this is considered acceptable if the aggregate metrics (MAE, R²) are within tolerance
   c) Running training on dedicated bare-metal hardware (not shared cloud instances)
   d) Storing the trained model in a git repository rather than a model registry

4. The most important MLOps skill for an infrastructure engineer (versus a data scientist) is:

   a) Understanding the mathematical derivation of gradient descent optimisation
   b) Building and operating the infrastructure pipeline that makes training reproducible and deployable — the data flow (data storage, feature pipelines), the training orchestration (Kubernetes Jobs, Argo Workflows, Kueue), the model registry (MLflow), and the serving platform (KServe); data scientists design the model architecture and evaluate its statistical properties; infrastructure engineers make it possible to run that training reliably, repeatedly, and at scale; the statistical concepts (what MAE means, what R² measures) are worth understanding at a high level, but deriving them from first principles is not an infrastructure engineer's job
   c) Writing Jupyter notebooks for exploratory data analysis
   d) Selecting the optimal machine learning algorithm for each business problem

**Answers:** 1-b, 2-b, 3-b, 4-b

## 9. Practical assignment

1. Generate a sample Brewbase demand dataset (100,000 rows) using the `generate_dataset()` function pattern above. Features: hour of day (0-23), day of week (0-6), temperature in Celsius (5-40), is_raining (boolean), store_id (1-10). Target: drinks_ordered (integer, correlated with temperature and hour). Train the GradientBoostingRegressor model on 80% of this data. Report MAE and R² on the 20% test set.
2. Package the training code into a Docker container with all dependencies pinned. Run the container twice with identical parameters. Verify that the MAE and R² are identical across both runs (to 3 decimal places). If they are not identical, identify which source of non-determinism is uncontrolled and fix it.
3. Research the market picture for MLOps roles in India (use job boards like Naukri.com or LinkedIn). What are the five most commonly required skills mentioned alongside "MLOps" in Indian job postings? How does this compare to the skills covered in C28-M3 through C28-M6? Write a 200-word gap analysis.

## 10. Lesson summary

The ML lifecycle has nine stages from data collection to retraining. Each stage produces an artefact (dataset, features, model weights, metrics) that must be versioned and tracked. ML systems differ from conventional software in three important ways: data dependence (the model's behaviour is determined by code + data + hyperparameters), non-determinism (training is random and must be pinned for reproducibility), and silent degradation (models fail without errors). DevOps maps onto MLOps but does not transfer directly: continuous training is triggered by data drift, not code pushes; rollback applies to model versions, not just code. Reproducible training requires pinning random seeds, all library versions, and the dataset version. Infrastructure engineers in MLOps own the pipeline and platform; data scientists own the model design and evaluation.

## 11. Further learning

- [Google: Hidden Technical Debt in Machine Learning Systems (2015)](https://papers.neurips.cc/paper/2015/file/86df7dcfd896fcaf2674f757a2463eba-Paper.pdf)
- [MLOps: Continuous delivery and automation pipelines in machine learning (Google Cloud)](https://cloud.google.com/architecture/mlops-continuous-delivery-and-automation-pipelines-in-machine-learning)
- [scikit-learn documentation](https://scikit-learn.org/stable/documentation.html)
- [MLflow documentation](https://mlflow.org/docs/latest/index.html)
- [FinOps Foundation: MLOps maturity model](https://www.finops.org/)
