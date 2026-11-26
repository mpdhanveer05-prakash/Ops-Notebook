---
id: C28-L09
title: "Model serving patterns and KServe"
course: C28
module: C28-M4
lesson_number: 9
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 160
---

## 1. Lesson introduction

Serving a machine learning model is not the same as serving a web API. The model binary is typically 10 MB to 100 GB. It must be loaded into memory before the first request, which may take 1-30 seconds. It has compute and memory characteristics unlike a typical stateless HTTP service. And it must be versioned and rolled out carefully — a new model version may change behaviour in ways that are not detectable with standard health checks. KServe (CNCF incubating) is a Kubernetes-native model serving platform that handles model loading, the Open Inference Protocol, canary rollouts, and autoscaling for ML models. This lesson covers the inference patterns, KServe's architecture, and deploying the Brewbase demand-forecast model as a KServe InferenceService.

## 2. Prerequisites

- C28-L07: Experiment tracking and model registry with MLflow
- C28-L08: ML pipelines and training on Kubernetes

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare online, batch, and streaming inference and choose a pattern for a use case
2. Deploy an InferenceService in KServe's raw (standard) deployment mode serving a registered model
3. Explain the Open Inference Protocol and model storage options including OCI model images
4. Configure a canary rollout of a new model version

## 4. Conceptual explanation

### Inference patterns

| Pattern | Description | Latency target | Infrastructure |
|---|---|---|---|
| Online inference | Synchronous request → response (REST/gRPC) | < 1 second | Model server (KServe, vLLM, Triton) |
| Batch inference | Offline job processes thousands of inputs | Minutes to hours | Kubernetes Job, Spark |
| Streaming inference | Continuous scoring on a data stream | < 100ms per event | Kafka consumer + model server |
| Edge inference | Model runs on device (phone, IoT) | < 10ms | Lightweight runtime (TFLite, CoreML) |

**Choosing the pattern:**
- If a human is waiting for the result: **online**
- If the result is used for a report or pre-computed feature: **batch**
- If the result feeds a real-time event pipeline: **streaming**
- If network latency is too high: **edge**

Brewbase's demand-forecast model runs as **batch inference**: at midnight, predict tomorrow's demand for each store and drink combination, write results to PostgreSQL, and the coffee procurement system reads them in the morning.

The menu-item recommendation (new feature): **online inference** — a customer opens the app, the model scores 20 menu items in < 100ms, and the top 3 are shown.

### KServe architecture

KServe (formerly KFServing, CNCF incubating since 2025) provides a Kubernetes CRD-based model serving platform.

**Core resource: InferenceService**

```yaml
# KServe InferenceService for the demand-forecast model (not executed — reference)
apiVersion: serving.kserve.io/v1beta1
kind: InferenceService
metadata:
  name: demand-forecast
  namespace: ml-serving
spec:
  predictor:
    model:
      modelFormat:
        name: sklearn           # Model flavour: scikit-learn
      storageUri: "pvc://mlflow-models/demand-forecast@champion"
      # Alternative: direct S3 path
      # storageUri: "s3://brewbase-mlflow/models/demand-forecast/champion/"
      resources:
        requests:
          cpu: "500m"
          memory: "1Gi"
        limits:
          cpu: "2"
          memory: "2Gi"
      protocolVersion: v2      # Open Inference Protocol v2
```

**KServe deployment modes:**

| Mode | Description | When to use |
|---|---|---|
| Raw (standard) | Direct Kubernetes Deployment + Service | Preferred for most cases; simple, debuggable |
| Serverless (Knative) | Scale-to-zero via Knative Serving | For models with sporadic, bursty traffic |

This course uses **raw deployment mode** (standard) — simpler to operate, easier to debug.

**KServe components:**

- **Storage initializer** (init container): downloads the model from the storage URI (PVC, S3, GCS) before the predictor container starts
- **Model server**: the container that loads the model and serves predictions (MLServer for sklearn; Triton for TensorFlow/PyTorch; vLLM for LLMs)
- **Queue proxy** (in Knative mode only): handles traffic buffering for scale-to-zero

### Open Inference Protocol (V2)

The Open Inference Protocol (OIP) v2 is a standardised REST and gRPC API for model inference. KServe implements it; Triton and MLServer also implement it, allowing client code to work with any model server.

**OIP V2 endpoints:**

```
GET  /v2                           # Server info
GET  /v2/health/live               # Liveness
GET  /v2/health/ready              # Readiness
GET  /v2/models/{model_name}       # Model metadata (input/output shapes)
POST /v2/models/{model_name}/infer # Prediction (the main endpoint)
```

**Making a V2 protocol inference request:**

```python
import requests
import numpy as np

KSERVE_URL = "http://demand-forecast.ml-serving.svc.cluster.local"


def predict_demand(
    hour: int,
    day_of_week: int,
    temperature_c: float,
    is_raining: bool,
    store_id: int,
) -> float:
    """
    Call the KServe demand-forecast model using the Open Inference Protocol v2.
    Returns the predicted number of drinks ordered.
    """
    # V2 protocol request payload
    payload = {
        "inputs": [
            {
                "name": "input",
                "shape": [1, 5],
                "datatype": "FP32",
                "data": [[
                    float(hour),
                    float(day_of_week),
                    float(temperature_c),
                    1.0 if is_raining else 0.0,
                    float(store_id),
                ]],
            }
        ]
    }

    resp = requests.post(
        f"{KSERVE_URL}/v2/models/demand-forecast/infer",
        json=payload,
        timeout=5.0,
    )
    resp.raise_for_status()

    # V2 protocol response: outputs list with name, shape, datatype, data
    outputs = resp.json()["outputs"]
    prediction = outputs[0]["data"][0]
    return float(prediction)
```

### Model storage: PVC, S3, and OCI model images

KServe's storage initializer supports multiple storage backends:

| URI format | Storage type | Example |
|---|---|---|
| `s3://bucket/path/` | AWS S3 or S3-compatible | `s3://brewbase-mlflow/models/champion/` |
| `gs://bucket/path/` | GCS | `gs://brewbase-mlflow/models/champion/` |
| `pvc://claim-name/path` | Kubernetes PersistentVolumeClaim | `pvc://mlflow-models/demand-forecast/` |
| `oci://registry/image:tag` | OCI image (model packaged as container layer) | `oci://ghcr.io/brewbase/demand-forecast:champion` |

**OCI model images** are a newer approach: the model weights are packaged as an OCI (container image) layer and pushed to a standard container registry. This enables:
- Signing models with cosign (supply-chain security)
- Reusing container registry caching infrastructure
- Atomic model version management (digest-based immutability)

```bash
# Package a model as an OCI image (not executed — reference)
# Using the OCI Model Packing spec (open standard)
# mlflow model package --model-path /mlruns/1/abc123/artifacts/model \
#   --format oci \
#   --tag ghcr.io/brewbase/demand-forecast:champion

# Push and sign
# docker push ghcr.io/brewbase/demand-forecast:champion
# cosign sign ghcr.io/brewbase/demand-forecast:champion
```

### Canary rollout for a new model version

```yaml
# KServe InferenceService with 10% canary traffic (not executed — reference)
apiVersion: serving.kserve.io/v1beta1
kind: InferenceService
metadata:
  name: demand-forecast
  namespace: ml-serving
spec:
  predictor:
    canaryTrafficPercent: 10  # 10% of traffic to the canary
    model:
      modelFormat:
        name: sklearn
      storageUri: "s3://brewbase-mlflow/models/demand-forecast/v5/"  # Production (v4)
      resources:
        requests:
          cpu: "500m"
          memory: "1Gi"
  predictor_canary:  # 10% of traffic goes here
    model:
      modelFormat:
        name: sklearn
      storageUri: "s3://brewbase-mlflow/models/demand-forecast/v5-candidate/"  # Canary
      resources:
        requests:
          cpu: "500m"
          memory: "1Gi"
```

**Promoting the canary:**

```bash
# After validating the canary metrics, promote to 100% (not executed — reference)
# kubectl patch inferenceservice demand-forecast -n ml-serving \
#   --type merge \
#   -p '{"spec": {"predictor": {"canaryTrafficPercent": 0}}}'
#
# This sets canary to 0% (all traffic to production), then remove canaryTrafficPercent entirely
# to finalise the promotion (replace production storage URI with the canary URI)
```

## 5. Architecture and working principles

```mermaid
graph TD
    CLIENT["Client application\n(HTTP V2 protocol)"]
    ISVC["InferenceService\n(KServe CRD)"]
    STORAGE_INIT["Storage initializer\n(init container: downloads model)"]
    S3["S3 / PVC\n(model weights)"]
    MLSERVER["MLServer\n(sklearn predictor)"]

    CLIENT -->|"POST /v2/models/.../infer"| ISVC
    ISVC --> STORAGE_INIT
    STORAGE_INIT -->|"download model"| S3
    STORAGE_INIT -->|"model on local disk"| MLSERVER
    MLSERVER -->|"prediction"| CLIENT
```

## 6. Lab: C28-LAB09 — Serve the demand-forecast model with KServe

**Objective:** Install KServe in standard mode on kind, serve the MLflow-registered model, call it with the V2 protocol, then configure a 10% canary.

```bash
# Step 1: Install KServe CRDs and controller (not executed — reference)
# kubectl apply -f https://github.com/kserve/kserve/releases/download/v0.14.0/kserve.yaml
# kubectl apply -f https://github.com/kserve/kserve/releases/download/v0.14.0/kserve-cluster-resources.yaml

# Wait for KServe controller
# kubectl wait --for=condition=available deployment/kserve-controller-manager -n kserve --timeout=120s

# Step 2: Create ml-serving namespace
# kubectl create namespace ml-serving

# Step 3: Create a PVC and copy the demand-forecast model from MLflow artefacts
# (The model was trained in C28-LAB07 and registered in MLflow)
# kubectl create pvc mlflow-models --namespace ml-serving --size 2Gi

# Step 4: Deploy the InferenceService
# kubectl apply -f demand-forecast-isvc.yaml -n ml-serving

# Step 5: Wait for the InferenceService to become Ready
# kubectl wait --for=condition=ready inferenceservice/demand-forecast -n ml-serving --timeout=120s
# kubectl get inferenceservice demand-forecast -n ml-serving
# → Expected: READY=True, URL=http://demand-forecast.ml-serving...

# Step 6: Call the model with V2 protocol
# kubectl port-forward svc/demand-forecast-predictor -n ml-serving 8080:80 &
# python predict.py --hour 8 --day 1 --temp 28 --rain false --store 3
# → Expected: {"drinks_predicted": 47}

# Step 7: Configure 10% canary
# kubectl patch inferenceservice demand-forecast -n ml-serving \
#   --type merge -p '{"spec": {"predictor": {"canaryTrafficPercent": 10}}}'

# Step 8: Send 20 requests and verify approximately 2 go to canary
# python load_test.py --requests 20 --url http://localhost:8080
# Check server header: X-Model-Version should show v4 ~18 times and v5 ~2 times
```

**Success criteria:** InferenceService is READY. V2 protocol inference returns a numeric prediction. Canary traffic split shows approximately 10/90% split over 20 requests (within 2× of expected).

## 7. Real-world engineering examples

**Spotify (batch inference):** Spotify's end-of-day recommendation pipeline runs as batch inference on 500 million user listening histories. At midnight UTC, a Kubernetes Job submits all user IDs to their model server, receives ranked recommendations, and writes them to a Cassandra cache that the mobile app reads from. Online inference would be too expensive — scoring 500 million users in real-time is not feasible. Batch inference computes all predictions overnight and serves them from cache with sub-millisecond latency.

**Monzo (online inference with canary):** Monzo's fraud detection model runs as online inference on every payment authorisation. When deploying a new model version, they use a 5% canary: 5% of transactions are scored by the new model, 95% by the old. If the new model's fraud catch rate is higher and false-positive rate is not worse (over a 48-hour window), they promote the new model to 100%. If the false-positive rate increases (more legitimate payments declined), they roll back automatically. KServe's canary mechanism is their implementation of this gradual rollout.

**Swiggy (streaming inference):** Swiggy (Indian food delivery) uses streaming inference for their ETA prediction during order fulfilment. When a driver's GPS location is updated (every 30 seconds), the new location is published to Kafka. A Kafka consumer fetches the driver's location, calls the ETA model, and updates the customer-facing ETA. The model must respond within the 30-second Kafka consumer timeout. This is the streaming inference pattern: Kafka event → model → event.

## 8. Knowledge check

1. KServe's storage initializer init container serves what purpose:

   a) It health-checks the model server before the first prediction request arrives
   b) It downloads the model binary from the storage URI (S3, GCS, PVC) to a local directory before the predictor container starts — without this, the predictor container would need to download the model at startup, which is slower and unreliable (the predictor's main container would need cloud credentials and retry logic); the init container pattern separates the model download (a one-time init operation) from the model loading and serving (the ongoing predictor work); if the download fails, the pod fails to start (crash loop) rather than failing silently at prediction time; the downloaded model is passed to the predictor via a shared volume between the init container and the predictor container
   c) It runs model validation checks (input schema, output range) before the model is exposed for requests
   d) It converts the model from one format to another (e.g., sklearn .pkl to ONNX) before serving

2. The Open Inference Protocol v2 provides what benefit over a custom REST API for each model:

   a) It compresses prediction payloads automatically for lower network bandwidth
   b) Any V2-compatible client works with any V2-compatible model server (KServe, Triton, MLServer) — without a standard, every model server has its own API; a client must have different code to call KServe, Triton, and vLLM; with V2, the same `POST /v2/models/{name}/infer` endpoint with the same payload schema works across all model servers; this is particularly valuable when migrating from one model server to another (e.g., from MLServer to vLLM for LLMs) — the client code does not change; the protocol also standardises error codes, batch input format, and metadata endpoints
   c) The V2 protocol encrypts prediction payloads end-to-end
   d) V2 protocol enforces a maximum prediction latency of 100ms, failing requests that take longer

3. The difference between online and batch inference for the Brewbase demand-forecast model is:

   a) Online inference uses the scikit-learn model; batch inference requires a deep learning model
   b) The demand-forecast model predicts tomorrow's demand for each store/drink combination — this is a batch operation (thousands of predictions run offline at midnight, results written to a database, consumed the next morning); no human is waiting for the prediction in real time; online inference would score one store/drink at a time in response to an API call; for this use case, batch is more cost-effective (a Kubernetes Job at midnight, not a continuously running model server); the menu recommendation model is the reverse — a customer is waiting for personalised recommendations in <100ms, so it must be online inference
   c) Batch inference uses streaming (Kafka) while online inference uses REST
   d) Batch inference cannot use KServe; it must use a Kubernetes Job with the model embedded in the container image

4. A 10% canary traffic split in KServe is used for model rollout because:

   a) KServe can only canary between two versions of the same model flavour (both sklearn, both PyTorch)
   b) A new model version may have degraded performance on specific input patterns that testing did not catch — by routing 10% of live traffic to the new version and 90% to the current version, the team collects real-world performance data before full rollout; if the canary version has higher error rate, higher latency, or worse prediction quality (measured by an online evaluation metric), it is rolled back by setting `canaryTrafficPercent: 0`; this is safer than A/B testing at 50/50 (which exposes half the users to a potentially worse model) and faster than a 1% canary (which takes longer to collect statistically significant data); 10% is the standard starting point
   c) KServe requires exactly 10% canary traffic — other percentages are not supported
   d) The canary model runs on a separate hardware node pool for isolation

**Answers:** 1-b, 2-b, 3-b, 4-b

## 9. Practical assignment

1. Install KServe on a kind cluster in raw (standard) deployment mode. Deploy the demand-forecast model from C28-LAB07 as an InferenceService. Wait for it to become Ready. Send 10 prediction requests using the V2 protocol client code from Section 4. Report: (a) model metadata from `GET /v2/models/demand-forecast`; (b) prediction results for 3 different input combinations; (c) cold-start time (time from pod creation to first successful prediction).
2. Configure a 10% canary rollout of a new model version (you can use the same model binary — the goal is to verify the traffic split mechanism). Send 100 requests using `predict_demand()` and add header tracking to identify which version served each request. Verify that approximately 10 of 100 requests went to the canary version.
3. Research the KServe InferenceService for serving PyTorch models (using Triton as the runtime). How does the `storageUri` for a Triton model repository differ from a scikit-learn model? What is the Triton model repository structure? Write an InferenceService YAML for a PyTorch sentiment analysis model stored at `s3://brewbase-models/sentiment-pytorch/`.

## 10. Lesson summary

Inference patterns: online (synchronous, <1s), batch (offline, minutes-hours), streaming (continuous, <100ms per event). Choose based on who is waiting for the result and at what rate. KServe (CNCF incubating) provides Kubernetes-native model serving with an InferenceService CRD. The storage initializer init container downloads the model binary before the predictor starts. The Open Inference Protocol v2 (`POST /v2/models/{name}/infer`) is the standard API shared by KServe, Triton, and MLServer. Canary rollouts split traffic between model versions (`canaryTrafficPercent: 10`) for safe rollout with real-traffic validation. Use raw (standard) deployment mode for most cases; Knative-based serverless mode for sporadic traffic needing scale-to-zero.

## 11. Further learning

- [KServe documentation](https://kserve.github.io/website/)
- [Open Inference Protocol v2 specification](https://github.com/kserve/open-inference-protocol)
- [MLServer documentation](https://mlserver.readthedocs.io/)
- [OCI model packaging](https://github.com/opencontainers/image-spec)
