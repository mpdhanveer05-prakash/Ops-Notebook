---
id: C28-L08
title: "ML pipelines and training on Kubernetes"
course: C28
module: C28-M3
lesson_number: 8
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 170
---

## 1. Lesson introduction

A Jupyter notebook is not a training pipeline. A training pipeline is a reproducible, schedulable, retryable sequence of steps — data preparation, feature engineering, training, evaluation, registration — that runs without human intervention. Kubernetes provides the compute platform for these pipelines: Argo Workflows for DAG orchestration, Kubernetes Jobs for training tasks, and Kueue for resource fair-sharing. This lesson builds the Brewbase demand-forecast training pipeline on Kubernetes: a multi-step Argo Workflow that prepares data, trains the model, evaluates it, and registers it in MLflow — with Kueue enforcing quotas so the ML team's training jobs do not starve production workloads.

## 2. Prerequisites

- C28-L07: Experiment tracking and model registry with MLflow
- C15-L08: Kubernetes Jobs and batch workloads

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare Kubeflow components, Argo Workflows, and Kubernetes Jobs for ML pipelines and training
2. Run a multi-step training pipeline on kind that logs to MLflow
3. Configure Kueue queues and quotas for fair-sharing of training capacity
4. Diagnose training jobs stuck in Pending because of quotas, requests, or node selection

## 4. Conceptual explanation

### Comparing ML orchestration options

| Tool | Model | Best for | Kubernetes footprint |
|---|---|---|---|
| Kubernetes Job | Single pod, one task | Simple one-off training | Minimal |
| Argo Workflows | DAG of steps, retries, artifacts | Multi-step ML pipelines | Argo controller + ~200 MB |
| Kubeflow Pipelines | DSL-defined ML pipelines (Python SDK) | Full ML platform with UI | Full Kubeflow stack ~2 GB |
| Kubeflow Trainer | Distributed training (PyTorch, TensorFlow) | Multi-GPU distributed training | Trainer operator |
| Kueue | Job queuing and fair-sharing | Admission control for all job types | Kueue controller |

**Kubeflow (CNCF graduated 2026):** Kubeflow is a large collection of components. Installing "Kubeflow" means choosing which components you need — the full stack is 2+ GB of pods. For most infrastructure engineers, the most useful components are: Kubeflow Pipelines (now partially overlaps with Argo Workflows) and Kubeflow Trainer (for distributed training). This lesson focuses on Argo Workflows, which is lighter and more general-purpose.

### Argo Workflows: multi-step ML pipeline

```yaml
# Argo Workflow: Brewbase demand forecast pipeline (not executed — reference)
apiVersion: argoproj.io/v1alpha1
kind: Workflow
metadata:
  generateName: demand-forecast-pipeline-
  namespace: ml-pipelines
spec:
  entrypoint: pipeline
  serviceAccountName: argo-workflow-sa
  arguments:
    parameters:
      - name: dataset-version
        value: "2025-11"
      - name: n-estimators
        value: "100"
      - name: max-depth
        value: "5"
      - name: learning-rate
        value: "0.1"

  templates:
    - name: pipeline
      dag:
        tasks:
          - name: prepare-data
            template: prepare-data
            arguments:
              parameters:
                - name: dataset-version
                  value: "{{workflow.parameters.dataset-version}}"

          - name: train
            template: train-model
            dependencies: [prepare-data]
            arguments:
              parameters:
                - name: n-estimators
                  value: "{{workflow.parameters.n-estimators}}"
                - name: max-depth
                  value: "{{workflow.parameters.max-depth}}"
                - name: learning-rate
                  value: "{{workflow.parameters.learning-rate}}"
                - name: data-path
                  value: "{{tasks.prepare-data.outputs.parameters.data-path}}"

          - name: evaluate
            template: evaluate-model
            dependencies: [train]
            arguments:
              parameters:
                - name: run-id
                  value: "{{tasks.train.outputs.parameters.run-id}}"
                - name: mae-threshold
                  value: "3.0"

          - name: register
            template: register-model
            dependencies: [evaluate]
            when: "{{tasks.evaluate.outputs.parameters.passed}} == true"
            arguments:
              parameters:
                - name: run-id
                  value: "{{tasks.train.outputs.parameters.run-id}}"

    - name: prepare-data
      inputs:
        parameters:
          - name: dataset-version
      outputs:
        parameters:
          - name: data-path
            valueFrom:
              path: /tmp/outputs/data-path.txt
      container:
        image: brewbase/ml-pipeline:v1.2.0
        command: ["python", "prepare_data.py"]
        args:
          - "--dataset-version={{inputs.parameters.dataset-version}}"
          - "--output-path=/tmp/outputs/data-path.txt"
        resources:
          requests:
            cpu: "500m"
            memory: "1Gi"
          limits:
            cpu: "2"
            memory: "4Gi"

    - name: train-model
      inputs:
        parameters:
          - name: n-estimators
          - name: max-depth
          - name: learning-rate
          - name: data-path
      outputs:
        parameters:
          - name: run-id
            valueFrom:
              path: /tmp/outputs/run-id.txt
      container:
        image: brewbase/ml-pipeline:v1.2.0
        command: ["python", "train.py"]
        args:
          - "--n-estimators={{inputs.parameters.n-estimators}}"
          - "--max-depth={{inputs.parameters.max-depth}}"
          - "--learning-rate={{inputs.parameters.learning-rate}}"
          - "--data-path={{inputs.parameters.data-path}}"
          - "--run-id-output=/tmp/outputs/run-id.txt"
        env:
          - name: MLFLOW_TRACKING_URI
            value: "http://mlflow.ml-platform.svc.cluster.local:5000"
        resources:
          requests:
            cpu: "2"
            memory: "4Gi"
          limits:
            cpu: "4"
            memory: "8Gi"

    - name: evaluate-model
      inputs:
        parameters:
          - name: run-id
          - name: mae-threshold
      outputs:
        parameters:
          - name: passed
            valueFrom:
              path: /tmp/outputs/passed.txt
      container:
        image: brewbase/ml-pipeline:v1.2.0
        command: ["python", "evaluate.py"]
        args:
          - "--run-id={{inputs.parameters.run-id}}"
          - "--mae-threshold={{inputs.parameters.mae-threshold}}"
          - "--passed-output=/tmp/outputs/passed.txt"
        env:
          - name: MLFLOW_TRACKING_URI
            value: "http://mlflow.ml-platform.svc.cluster.local:5000"
        resources:
          requests:
            cpu: "500m"
            memory: "1Gi"

    - name: register-model
      inputs:
        parameters:
          - name: run-id
      container:
        image: brewbase/ml-pipeline:v1.2.0
        command: ["python", "register.py"]
        args:
          - "--run-id={{inputs.parameters.run-id}}"
          - "--model-name=brewbase-demand-forecast"
          - "--alias=champion"
        env:
          - name: MLFLOW_TRACKING_URI
            value: "http://mlflow.ml-platform.svc.cluster.local:5000"
        resources:
          requests:
            cpu: "100m"
            memory: "256Mi"
```

### Kueue: job queuing and fair-sharing

Kueue provides admission control for Kubernetes batch workloads. It prevents training jobs from consuming all cluster resources, starving production workloads.

**Kueue concepts:**
- **ResourceFlavor**: represents a class of nodes (e.g., CPU nodes, GPU nodes) with specific labels
- **ClusterQueue**: defines the resource limits for a "queue" (e.g., 16 CPUs for the ML team)
- **LocalQueue**: a namespaced queue that teams submit jobs to; backed by one ClusterQueue

```yaml
# ResourceFlavor: standard CPU nodes (not executed — reference)
apiVersion: kueue.x-k8s.io/v1beta1
kind: ResourceFlavor
metadata:
  name: standard-cpu
spec:
  nodeLabels:
    node.kubernetes.io/instance-type: "m7g.xlarge"
---
# ClusterQueue: ML team gets 16 CPU and 32 Gi total
apiVersion: kueue.x-k8s.io/v1beta1
kind: ClusterQueue
metadata:
  name: ml-team-queue
spec:
  namespaceSelector:
    matchLabels:
      kueue.x-k8s.io/queue-access: "true"
  resourceGroups:
    - coveredResources: ["cpu", "memory"]
      flavors:
        - name: standard-cpu
          resources:
            - name: cpu
              nominalQuota: "16"
            - name: memory
              nominalQuota: "32Gi"
---
# LocalQueue in ml-pipelines namespace
apiVersion: kueue.x-k8s.io/v1beta1
kind: LocalQueue
metadata:
  name: ml-pipelines-queue
  namespace: ml-pipelines
spec:
  clusterQueueName: ml-team-queue
```

**Submitting a Job through Kueue:**

```yaml
# Kubernetes Job submitted through Kueue (not executed — reference)
apiVersion: batch/v1
kind: Job
metadata:
  name: demand-forecast-train
  namespace: ml-pipelines
  labels:
    kueue.x-k8s.io/queue-name: ml-pipelines-queue  # ← tells Kueue to manage this job
spec:
  template:
    spec:
      containers:
        - name: train
          image: brewbase/ml-pipeline:v1.2.0
          command: ["python", "train.py"]
          resources:
            requests:
              cpu: "4"       # Kueue checks: does ml-team-queue have 4 CPU available?
              memory: "8Gi"  # If not, the job waits in the queue
      restartPolicy: Never
```

### Diagnosing training jobs stuck in Pending

The most common causes of Pending training jobs:

**Cause 1: Kueue quota exceeded**

```bash
# Diagnose: job stays in Pending, no pod created (not executed — reference)
# kubectl get job demand-forecast-train -n ml-pipelines
# → Status: Pending (no ACTIVE pods)

# Check the LocalQueue status
# kubectl describe localqueue ml-pipelines-queue -n ml-pipelines
# → Look for: "Pending workloads: 1" and "Used CPU: 16/16" (quota exhausted)

# Fix: either increase the ClusterQueue quota, or wait for another job to finish

# Check which jobs are consuming quota
# kubectl get workloads -n ml-pipelines
# → Lists admitted (running) and pending (queued) workloads
```

**Cause 2: ResourceFlavor node label mismatch**

```bash
# Diagnose: Kueue admits the job but pod stays in Pending (not executed — reference)
# kubectl describe pod demand-forecast-train-xxxxx -n ml-pipelines
# → Events: "0/3 nodes are available: 3 node(s) didn't match Pod's node affinity/selector"

# Check the ResourceFlavor label selector
# kubectl get resourceflavor standard-cpu -o yaml
# → nodeLabels: node.kubernetes.io/instance-type: "m7g.xlarge"

# Check actual node labels
# kubectl get nodes --show-labels | grep instance-type
# → Label is: node.kubernetes.io/instance-type: "m7g.2xlarge"  ← MISMATCH

# Fix: update the ResourceFlavor to use the correct label
# or label the nodes with the label Kueue expects
```

**Cause 3: Insufficient resource requests in the Job**

```bash
# Diagnose: Kueue reports "inadmissible" for the workload (not executed — reference)
# kubectl describe workload demand-forecast-train-xxxxx -n ml-pipelines
# → Condition: "Inadmissible" reason: "Quota exceeded"
# → details: "requested 20 CPUs, quota is 16 CPUs"

# Fix: reduce the job's resource requests to fit within the quota
# or submit as a lower-priority workload and let Kueue queue it
```

**Priority classes with Kueue:**

```yaml
# PriorityClass for ML training (lower priority than production) (not executed — reference)
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: ml-training
value: 50
preemptionPolicy: Never
description: "Lower priority for ML training jobs — production workloads take precedence"
```

## 5. Architecture and working principles

```mermaid
graph TD
    GIT["Git repository\n(pipeline code)"]
    ARGO["Argo Workflows\n(DAG orchestrator)"]
    KUEUE["Kueue\n(quota + admission)"]
    JOB1["prepare-data job\n(Kubernetes Pod)"]
    JOB2["train job\n(Kubernetes Pod)"]
    JOB3["evaluate job\n(Kubernetes Pod)"]
    JOB4["register job\n(Kubernetes Pod)"]
    MLFLOW["MLflow\n(tracking + registry)"]

    GIT -->|"trigger"| ARGO
    ARGO -->|"submit Job"| KUEUE
    KUEUE -->|"admit (quota ok)"| JOB1
    KUEUE -->|"admit (quota ok)"| JOB2
    KUEUE -->|"admit (quota ok)"| JOB3
    KUEUE -->|"admit (quota ok)"| JOB4
    JOB2 -->|"log run"| MLFLOW
    JOB3 -->|"check metrics"| MLFLOW
    JOB4 -->|"register model"| MLFLOW
```

## 6. Lab: C28-LAB08 — Training jobs that never start

**Objective:** A provided Argo Workflows pipeline (prepare, train, evaluate, register) is queued through Kueue but its training step stays Pending. Diagnose a ClusterQueue quota smaller than the job's request and a missing ResourceFlavor label, fix them, and run the pipeline to a registered model in MLflow.

```bash
# Starting environment (not executed — reference)
# A kind cluster has: Argo Workflows, Kueue, MLflow (from C28-LAB07) installed
# A pipeline YAML is provided but its training step stays Pending

# Step 1: Submit the pipeline
# argo submit demand-forecast-pipeline.yaml -n ml-pipelines
# → Workflow created, but train step stays in Pending

# Step 2: Check the Argo Workflow status
# argo get demand-forecast-pipeline-xxxxx -n ml-pipelines
# → prepare-data: Succeeded
# → train: Pending  ← stuck here

# Step 3: Check the Kueue workload
# kubectl get workloads -n ml-pipelines
# → demand-forecast-train-xxxxx: Inadmissible

# Step 4: Describe the workload to find why it's inadmissible
# kubectl describe workload demand-forecast-train-xxxxx -n ml-pipelines
# → "requested 20 cpu, quota is 16 cpu" ← quota too small

# Step 5: Check the train job's resource requests
# kubectl get job demand-forecast-train-xxxxx -n ml-pipelines -o yaml | grep -A5 resources
# → cpu: "20"  ← too large (the pipeline YAML has a bug)

# Fix A: Reduce the train job CPU request to 8
# Edit the pipeline YAML: change cpu: "20" to cpu: "8"
# Re-submit the pipeline

# Step 6: Pipeline re-submitted, train still Pending
# kubectl describe pod demand-forecast-train-xxxxx-xxxxx -n ml-pipelines
# → "0/3 nodes are available: 3 node(s) didn't match Pod's node affinity/selector"

# Step 7: Check ResourceFlavor labels
# kubectl get resourceflavor standard-cpu -o yaml
# → nodeLabels: node-type: "compute"

# Check actual node labels
# kubectl get nodes --show-labels | grep node-type
# → No nodes have label "node-type=compute"

# Fix B: Add the node label to the kind worker nodes
# kubectl label node kind-worker node-type=compute
# kubectl label node kind-worker2 node-type=compute

# Step 8: Verify pipeline runs to completion
# argo watch demand-forecast-pipeline-xxxxx -n ml-pipelines
# → prepare-data: Succeeded
# → train: Succeeded
# → evaluate: Succeeded
# → register: Succeeded (MAE < threshold)

# Step 9: Verify model registered in MLflow
# mlflow models list --name brewbase-demand-forecast
```

**Success criteria:** The Argo Workflow runs all four steps to Succeeded. The model is registered in MLflow with the `champion` alias. `argo list -n ml-pipelines` shows the workflow as Succeeded.

## 7. Real-world engineering examples

**Spotify (Argo Workflows for ML):** Spotify runs thousands of ML training workflows per day using Argo Workflows on Kubernetes. Each workflow is triggered by a data freshness signal (new training data arrived in their data lake) rather than a schedule. Kueue controls admission: high-priority retraining workflows (for real-time recommendation models) are admitted immediately; low-priority hyperparameter search workflows queue behind them. During a data lake incident (no new data for 6 hours), Argo correctly blocked pipeline execution at the data preparation step rather than training on stale data.

**LinkedIn (Kubeflow Trainer for distributed training):** LinkedIn uses Kubeflow Trainer for distributed PyTorch training of their member recommendation models. Their models require 8-32 GPU nodes and take 6-20 hours to train. Kueue manages GPU admission, ensuring that ad-hoc research training jobs do not block scheduled nightly retraining. Each distributed training job specifies a PriorityClass (nightly-retrain: 1000, research: 100) so Kueue can preempt research jobs if a nightly retraining slot opens.

**Zomato (Kubernetes Jobs for training):** Zomato's ML team started with Argo Workflows for their ETA model training but found the Argo overhead (workflow controller, server, archiving) too large for their early-stage ML platform. They simplified to plain Kubernetes Jobs with a custom Python wrapper that handles step sequencing and MLflow logging. This "simpler is better" approach let them reach Level 1 MLOps faster, with the plan to adopt Argo Workflows at Level 2 when they need DAG dependencies and retries.

## 8. Knowledge check

1. Kueue's ClusterQueue `nominalQuota` is different from a Kubernetes ResourceQuota because:

   a) ClusterQueue quota applies per namespace while ResourceQuota applies cluster-wide
   b) Kueue's ClusterQueue manages admission for batch workloads (Jobs, Argo Workflows, training jobs) in a queue — if a job requests more CPU than is available in the queue, Kueue holds the job in a "pending" state until capacity is freed; Kubernetes ResourceQuota limits total resource usage across all pods in a namespace (live pods only); Kueue's queue can hold multiple pending jobs and admits them in order as capacity frees up; ResourceQuota rejects the pod creation entirely with no queuing; for ML training, queuing is the correct behaviour — a training job should wait for capacity, not fail with "ResourceQuota exceeded" and require manual retry
   c) ClusterQueue quota can be exceeded by paying more to the cloud provider
   d) Kueue ClusterQueue is namespace-scoped while ResourceQuota is cluster-scoped

2. Argo Workflows DAG `dependencies` between steps ensure:

   a) Steps run in parallel regardless of data dependencies to maximise throughput
   b) A step does not start until all steps in its `dependencies` list have completed successfully — this enforces data flow order: the train step does not start until prepare-data finishes (and outputs the data path); if prepare-data fails, train never starts; the `outputs.parameters` mechanism passes data between steps (output written to a file, Argo reads the file and passes it as an input to the next step); the `when` condition allows conditional steps (register only if evaluate passed); this is the core value of a workflow DAG: steps run in parallel where possible, in sequence where required by dependencies
   c) Dependencies create a Kubernetes CRD that holds the output data between steps
   d) Steps with dependencies run on the same Kubernetes node as their dependency step

3. The most common cause of a Kueue Workload being "Inadmissible" is:

   a) The Job's container image cannot be pulled from the registry
   b) The Job's resource requests exceed the ClusterQueue's nominalQuota for a resource (CPU or memory) — Kueue computes the total resource request of all pods in the Job and compares it to the ClusterQueue's available capacity; if any resource exceeds the quota, the whole Job is "Inadmissible" and queued; the fix is either to reduce the Job's requests (if they are over-requested), to increase the ClusterQueue quota (if the team legitimately needs more capacity), or to wait for currently-running jobs to finish and free capacity; "Inadmissible" and "Admitted" are Kueue-specific Workload conditions; a Kueue Workload in "Admitted" state has had its jobs admitted to the cluster
   c) The ResourceFlavor node labels do not match any node in the cluster
   d) The namespace does not have a LocalQueue created

4. Argo Workflows' `outputs.parameters.valueFrom.path` mechanism works by:

   a) Saving the output to an S3 bucket and passing the S3 URL to the next step
   b) Writing a value to a file at the specified path inside the container; Argo reads that file after the step completes and stores the value as a parameter that can be referenced by downstream steps via `{{tasks.<step-name>.outputs.parameters.<param-name>}}`; this is how the train step passes its MLflow run ID to the evaluate step (train writes the run ID to `/tmp/outputs/run-id.txt`; Argo reads it; evaluate receives it as an input parameter); the file must exist when the container exits or the step fails; this is simpler than environment variables (which cannot be read by Argo) or Kubernetes Secrets (which are for sensitive data)
   c) The output parameter is stored in the Workflow's etcd entry for other steps to read
   d) Argo mounts a shared persistent volume that all steps in the DAG can read from and write to

**Answers:** 1-b, 2-b, 3-b, 4-b

## 9. Practical assignment

1. Install Argo Workflows on a kind cluster. Submit the demand-forecast pipeline YAML from Section 4. Monitor the pipeline with `argo watch`. Verify that all four steps (prepare-data, train, evaluate, register) complete successfully and the model appears in MLflow with the champion alias.
2. Install Kueue on the same kind cluster. Create a ClusterQueue with `nominalQuota: cpu: 4`. Create a LocalQueue in the `ml-pipelines` namespace. Submit two training jobs simultaneously, each requesting 3 CPU. Observe that the first job is admitted (runs) while the second is queued (Pending). After the first job completes, verify that the second job is automatically admitted and runs.
3. Inject the lab fault: modify the ClusterQueue to `nominalQuota: cpu: 1`. Submit a training job requesting 2 CPU. Observe the "Inadmissible" status. Fix the ClusterQueue quota to 8 CPU. Verify the job is now admitted and runs successfully. Write a runbook entry (200 words) describing this diagnostic procedure for on-call engineers who may encounter this scenario.

## 10. Lesson summary

ML training pipelines on Kubernetes use Argo Workflows for DAG orchestration (multi-step dependencies, retries, conditional steps) and Kubernetes Jobs for the individual training steps. Kueue provides admission control: a ClusterQueue defines resource limits; a LocalQueue in each namespace submits jobs to the ClusterQueue; jobs queue if the quota is exhausted and are admitted when capacity frees. The most common Kueue failure modes: "Inadmissible" (quota exceeded — reduce requests or increase quota) and pod Pending after Kueue admits the job (ResourceFlavor node label mismatch — align the ResourceFlavor selector with actual node labels). Argo Workflows passes data between steps via the `outputs.parameters.valueFrom.path` mechanism. Kubeflow Pipelines and Kubeflow Trainer are relevant for full ML platforms and distributed training, but Argo Workflows + Kubernetes Jobs is the lighter starting point.

## 11. Further learning

- [Argo Workflows documentation](https://argo-workflows.readthedocs.io/)
- [Kueue documentation](https://kueue.sigs.k8s.io/docs/)
- [Kubeflow documentation](https://www.kubeflow.org/docs/)
- [Kueue: queuing and admission for Kubernetes](https://github.com/kubernetes-sigs/kueue)
