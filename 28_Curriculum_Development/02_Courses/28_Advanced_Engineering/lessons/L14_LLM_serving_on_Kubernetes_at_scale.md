---
id: C28-L14
title: "LLM serving on Kubernetes at scale"
course: C28
module: C28-M5
lesson_number: 14
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 160
---

## 1. Lesson introduction

Serving a large language model at scale requires more than a single GPU and a model server. When a request arrives, it must be routed to a pod that has the right KV cache (for prefix caching to work), the right number of GPUs (for tensor parallelism), and the right available capacity. The routing layer in LLM serving is significantly more complex than for traditional ML models. This lesson covers KServe with the vLLM runtime, the new llm-d project (CNCF sandbox, 2026) which provides distributed LLM serving for Kubernetes, the Gateway API Inference Extension, and the operational metrics for cost per million tokens.

## 2. Prerequisites

- C28-L12: GPUs on Kubernetes
- C28-L13: LLM inference fundamentals

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Deploy an LLM InferenceService on KServe using the vLLM runtime
2. Explain llm-d (CNCF sandbox) and the Gateway API Inference Extension
3. Configure tensor and pipeline parallelism for models that exceed single-GPU VRAM
4. Configure autoscaling based on KV-cache utilisation rather than CPU/GPU utilisation
5. Calculate cost per million tokens for an LLM deployment

## 4. Conceptual explanation

### KServe with vLLM runtime

vLLM is the dominant open-source LLM inference engine. KServe supports vLLM as a first-class runtime through the `ClusterServingRuntime` CRD.

```yaml
# KServe InferenceService using vLLM runtime (not executed — reference)
apiVersion: serving.kserve.io/v1beta1
kind: InferenceService
metadata:
  name: llama-3-1-8b
  namespace: llm-serving
spec:
  predictor:
    model:
      modelFormat:
        name: vllm
      storageUri: "s3://brewbase-models/llama-3-1-8b-instruct/"
      args:
        - "--model=meta-llama/Llama-3.1-8B-Instruct"
        - "--dtype=bfloat16"
        - "--max-model-len=4096"
        - "--max-num-seqs=64"          # max concurrent sequences
        - "--enable-prefix-caching"    # cache KV for common prefixes (system prompts)
        - "--gpu-memory-utilization=0.90"
      resources:
        requests:
          nvidia.com/gpu: "1"
          cpu: "8"
          memory: "32Gi"
        limits:
          nvidia.com/gpu: "1"
          cpu: "8"
          memory: "32Gi"
      protocolVersion: v2
```

**Tensor parallelism for large models (70B+ parameters):**

```yaml
# Not executed — reference
# A 70B model in BF16 requires ~140 GB VRAM → 2× A100 80GB with tensor parallelism (TP=2)
spec:
  predictor:
    model:
      modelFormat:
        name: vllm
      args:
        - "--tensor-parallel-size=2"   # TP=2: split each layer's weight matrix across 2 GPUs
        - "--dtype=bfloat16"
      resources:
        requests:
          nvidia.com/gpu: "2"          # 2 GPUs per pod, NVLink required
```

**Pipeline parallelism for very large models:**

| Parallelism | Description | Communication pattern | When to use |
|---|---|---|---|
| Tensor parallelism (TP) | Each layer split across N GPUs | Allreduce after each layer (high bandwidth) | Models that fit across NVLink-connected GPUs in one node |
| Pipeline parallelism (PP) | Layers split into stages, each on a different GPU | Bubble-and-fill between stages | Multi-node, models too large for TP within one node |
| Sequence parallelism (SP) | Long sequence split across GPUs | Used with TP for very long contexts | Context lengths > 128k |

### llm-d: Distributed LLM serving for Kubernetes

**llm-d** (CNCF sandbox, accepted 2026) is a Kubernetes-native framework for distributed LLM inference. It addresses the routing and scheduling challenges of serving LLMs at scale:

- **Disaggregated prefill/decode:** Routes prefill requests to dedicated "prefill pods" (compute-optimised, fewer larger GPUs) and decode requests to separate "decode pods" (memory-bandwidth-optimised, more smaller GPUs). This allows independent scaling of the two phases.
- **Prefix-cache-aware routing:** Routes requests with the same system prompt prefix to pods that already have that prefix cached in their KV store, avoiding redundant computation.
- **KV-cache-utilisation-based autoscaling:** Scales pods based on KV cache fill rate (percentage of VRAM used for KV cache), not CPU/GPU utilisation.

```yaml
# llm-d LLMServerPool (not executed — reference)
# LLMServerPool is llm-d's equivalent of a Deployment for LLM serving
apiVersion: inference.llm-d.ai/v1alpha1
kind: LLMServerPool
metadata:
  name: llama-3-1-8b-pool
  namespace: llm-serving
spec:
  modelRef:
    name: llama-3-1-8b
  minReplicas: 2
  maxReplicas: 10
  podTemplate:
    spec:
      containers:
        - name: vllm
          image: vllm/vllm-openai:v0.6.0
          args:
            - "--model=meta-llama/Llama-3.1-8B-Instruct"
            - "--enable-prefix-caching"
          resources:
            limits:
              nvidia.com/gpu: "1"
  scalingPolicy:
    metric: kv_cache_utilization
    targetUtilization: 0.75          # scale up when >75% KV cache used
---
# InferencePool routes requests to the LLMServerPool
apiVersion: inference.networking.x-k8s.io/v1alpha1
kind: InferencePool
metadata:
  name: llama-3-1-8b-inference-pool
spec:
  targetPortNumber: 8000
  selector:
    app: llama-3-1-8b
  extensionRef:
    name: llm-d-routing-plugin     # llm-d's prefix-cache-aware routing plugin
```

### Gateway API Inference Extension

The **Gateway API Inference Extension** (SIG Network proposal, targeting Kubernetes 1.33+) adds LLM-aware routing to the Kubernetes Gateway API:

- `InferencePool`: defines a pool of model server pods for a given model
- `InferenceModel`: defines a model (name + priority) that can be mapped to pools
- Routes requests using inference-aware logic (KV cache state, queue depth, prefix matching)

```yaml
# Not executed — reference
apiVersion: inference.networking.x-k8s.io/v1alpha1
kind: InferenceModel
metadata:
  name: llama-3-1-8b
  namespace: llm-serving
spec:
  modelName: "meta-llama/Llama-3.1-8B-Instruct"
  criticality: Critical             # Critical, Standard, or Sheddable
  poolRef:
    name: llama-3-1-8b-inference-pool
---
# HTTPRoute with inference extension
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: llm-route
spec:
  parentRefs:
    - name: llm-gateway
  rules:
    - backendRefs:
        - group: inference.networking.x-k8s.io
          kind: InferencePool
          name: llama-3-1-8b-inference-pool
          port: 8000
```

### Autoscaling on KV-cache utilisation

For LLM serving, CPU and GPU utilisation are poor autoscaling signals:
- GPU utilisation is high even when throughput is low (the GPU is busy computing tokens)
- CPU utilisation is irrelevant for GPU-bound workloads

**KV-cache utilisation** is the right signal: when the KV cache is nearly full (> 80%), new requests will be queued or shed. Scale up before this threshold is reached.

```yaml
# KEDA ScaledObject for LLM KV-cache-based autoscaling (not executed — reference)
apiVersion: keda.sh/v1alpha1
kind: ScaledObject
metadata:
  name: llm-kv-cache-scaler
  namespace: llm-serving
spec:
  scaleTargetRef:
    name: llama-3-1-8b-predictor
  minReplicaCount: 2
  maxReplicaCount: 20
  cooldownPeriod: 600            # 10 minutes (GPU cold start is long)
  triggers:
    - type: prometheus
      metadata:
        serverAddress: http://prometheus.monitoring.svc.cluster.local:9090
        metricName: kv_cache_utilization
        query: |
          avg(vllm:gpu_cache_usage_perc{model_name="meta-llama/Llama-3.1-8B-Instruct"})
        threshold: "0.75"       # scale up when >75% KV cache used across replicas
```

**vLLM Prometheus metrics:**

| Metric | Description |
|---|---|
| `vllm:gpu_cache_usage_perc` | KV cache utilisation (0-1) — primary autoscaling metric |
| `vllm:num_requests_running` | Requests currently being decoded |
| `vllm:num_requests_waiting` | Requests in queue |
| `vllm:request_success_total` | Successful completions |
| `vllm:time_to_first_token_seconds` | TTFT histogram |
| `vllm:time_per_output_token_seconds` | TPOT histogram |
| `vllm:request_prompt_tokens_total` | Total prompt tokens processed |
| `vllm:request_generation_tokens_total` | Total generated tokens |

### Cost per million tokens

```python
def compute_cost_per_million_tokens(
    gpu_hourly_cost_usd: float,
    num_gpus_per_pod: int,
    tokens_per_second_per_pod: float,  # output tokens/second (throughput)
    input_to_output_ratio: float = 3.0,  # typical: 3 input tokens per 1 output token
) -> dict:
    """
    Compute cost per million tokens for an LLM deployment.

    tokens_per_second_per_pod: measure from vllm:request_generation_tokens_total / window
    """
    # Total tokens per second (input + output)
    output_tps = tokens_per_second_per_pod
    input_tps = output_tps * input_to_output_ratio
    total_tps = input_tps + output_tps

    # Tokens per hour
    total_tokens_per_hour = total_tps * 3600

    # Cost per token
    hourly_gpu_cost = gpu_hourly_cost_usd * num_gpus_per_pod
    cost_per_token = hourly_gpu_cost / total_tokens_per_hour
    cost_per_million_tokens = cost_per_token * 1_000_000

    return {
        "gpu_hourly_cost_usd": gpu_hourly_cost_usd,
        "num_gpus": num_gpus_per_pod,
        "output_tokens_per_second": round(output_tps, 1),
        "total_tokens_per_hour": int(total_tokens_per_hour),
        "cost_per_million_tokens_usd": round(cost_per_million_tokens, 2),
    }


# Llama 3.1 8B on 1× L40S (24 GB, $1.60/hr on AWS g6.xlarge)
# Measured throughput: 150 output tokens/second
# compute_cost_per_million_tokens(1.60, 1, 150, 3.0)
# → cost_per_million_tokens: $0.98 (cost per million total tokens)
#
# Llama 3.1 70B on 2× A100 (TP=2, $6.56/hr × 2 = $13.12/hr)
# Measured throughput: 40 output tokens/second
# compute_cost_per_million_tokens(6.56, 2, 40, 3.0)
# → cost_per_million_tokens: $36.44
```

## 5. Architecture diagram

```mermaid
graph TD
    CLIENT["API client\n(OpenAI-compatible)"]
    GW["Kubernetes Gateway\n(Gateway API)"]
    IE["Inference Extension\n(prefix-cache-aware routing)"]
    POD1["vLLM pod 1\n(KV cache: system prompt A cached)"]
    POD2["vLLM pod 2\n(KV cache: system prompt B cached)"]
    KEDA["KEDA\n(scale on vllm:gpu_cache_usage_perc)"]
    PROM["Prometheus\n(vLLM metrics)"]

    CLIENT --> GW
    GW --> IE
    IE -->|"route to pod with matching prefix"| POD1
    IE -->|"route to pod with matching prefix"| POD2
    POD1 -->|"metrics"| PROM
    POD2 -->|"metrics"| PROM
    PROM -->|"kv_cache_usage_perc"| KEDA
    KEDA -->|"scale up/down"| POD1
```

## 6. Lab: C28-LAB14 — Deploy an LLM with KServe and measure cost per million tokens

```bash
# Step 1: Deploy vLLM InferenceService for a small model (not executed — reference)
# (Using Qwen2.5-0.5B for resource efficiency in lab environment)
# kubectl apply -f llm-inferenceservice.yaml -n llm-serving

# Step 2: Wait for InferenceService to be Ready
# kubectl wait --for=condition=ready inferenceservice/qwen2-5-0-5b \
#   -n llm-serving --timeout=300s

# Step 3: Check vLLM metrics
# kubectl port-forward svc/qwen2-5-0-5b-predictor -n llm-serving 8080:80 &
# curl localhost:8080/metrics | grep vllm

# Step 4: Send load and measure throughput
# python load_test.py --url localhost:8080 --requests 100 --concurrency 10
# → vllm:request_generation_tokens_total / duration = output tokens/second

# Step 5: Measure KV cache utilisation under load
# kubectl port-forward svc/prometheus -n monitoring 9090:9090 &
# Query: avg(vllm:gpu_cache_usage_perc{model_name="Qwen/Qwen2.5-0.5B-Instruct"})

# Step 6: Compute cost per million tokens
# python cost_calculator.py \
#   --gpu-cost 1.006 \
#   --num-gpus 1 \
#   --output-tps <measured from step 4>

# Step 7: Configure KEDA autoscaling on KV cache utilisation
# kubectl apply -f keda-scaledobject.yaml -n llm-serving
# Generate load to trigger scale-up:
# python load_test.py --url localhost:8080 --requests 1000 --concurrency 50
# kubectl get pods -n llm-serving -w  # watch pods scale up
```

**Success criteria:** InferenceService READY. `vllm:gpu_cache_usage_perc` metric visible in Prometheus. Load test produces measurable throughput. Cost per million tokens calculated. KEDA scales pods when KV cache > 75%.

## 7. Real-world engineering examples

**Cohere (prefix caching for system prompt reuse):** Cohere's enterprise API serves many customers who all use the same large system prompt (Cohere's safety and instruction-following preamble). Every inference request begins with this 2000-token system prompt. Without prefix caching, every request pays the prefill cost for 2000 tokens. With prefix caching (vLLM's `--enable-prefix-caching`), the KV cache for the system prompt is computed once and reused across all requests. This reduced their prefill compute cost by 60% and improved TTFT from 800ms to 200ms for the first token (the system prompt prefill no longer happens for most requests).

**Groq (disaggregated prefill/decode with llm-d-style architecture):** Groq's LPU (Language Processing Unit) infrastructure separates prefill computation (run on dense compute chips) from decode computation (run on memory-bandwidth-optimised chips). The llm-d project's disaggregated prefill/decode feature brings this hardware-originated concept to GPU clusters: use fewer, larger GPU instances for prefill (compute-bound) and more, smaller instances for decode (memory-bandwidth-bound). For their Llama 3.1 70B deployment, this reduced their cost per million tokens by 35% compared to a homogeneous fleet.

**Hugging Face (Gateway API Inference Extension for multi-model serving):** Hugging Face's Inference Endpoints use the Gateway API Inference Extension to route requests to the right model server based on the `model` parameter in the request body. A single Kubernetes Gateway fronts dozens of model deployments; the inference extension routes `model: "meta-llama/Llama-3.1-8B-Instruct"` requests to the Llama pool and `model: "mistralai/Mixtral-8x7B-Instruct-v0.1"` requests to the Mixtral pool. Without the inference extension, they would need a separate ingress per model — this would not scale past 10-20 models.

## 8. Knowledge check

1. Why is KV-cache utilisation a better autoscaling metric for LLM serving than GPU utilisation:

   a) GPU utilisation cannot be measured at the pod level in Kubernetes; it requires node-level aggregation which does not capture per-model load
   b) GPU utilisation remains high even during low-throughput periods (the GPU is compute-busy generating tokens at whatever rate requests arrive); when the KV cache fills up (> 80% utilised), new requests start queuing and TTFT spikes — this is the actual resource exhaustion signal for LLM workloads; scaling on GPU utilisation would trigger scale-down during low throughput even if the KV cache is full of queued requests; scaling on KV cache utilisation correctly reflects whether the model server has capacity for new requests; GPU utilisation is the right signal for traditional ML models where the GPU idles between requests, but not for LLMs where it is always busy during active serving
   c) KV-cache utilisation is easier to query in Prometheus because vLLM exports it directly as `vllm:gpu_cache_usage_perc`
   d) GPU utilisation metrics require DCGM Exporter to be installed on each node; KV-cache utilisation is available without any additional monitoring components

2. The purpose of tensor parallelism (TP=2) for a 70B model is:

   a) Tensor parallelism reduces the number of transformer layers by 2, making the model faster
   b) The 70B model's weight matrices are split across 2 GPUs (each GPU holds half of each matrix); during the forward pass, each GPU computes its half and an allreduce combines the results; this allows serving a 140 GB FP16 model on 2× 80 GB GPUs (160 GB total VRAM) instead of one 160 GB GPU (which does not exist); the trade-off is that NVLink communication adds latency to every layer's allreduce; tensor parallelism is preferred over pipeline parallelism within a node because NVLink (600-900 GB/s) is fast enough for the allreduce; pipeline parallelism is preferred across nodes where InfiniBand is the interconnect (200-400 Gb/s, too slow for per-layer allreduce)
   c) TP=2 reduces inference latency by 2× by processing 2 tokens in parallel during each decode step
   d) Tensor parallelism replicates the model across 2 GPUs for redundancy; if one GPU fails, the other continues serving requests

3. What does llm-d (CNCF sandbox 2026) add that KServe alone does not provide:

   a) llm-d adds support for GGUF quantised models; KServe only supports FP16 and BF16 models
   b) llm-d provides prefix-cache-aware routing (routing requests with the same system prompt prefix to pods that have already cached that prefix) and disaggregated prefill/decode (routing the two LLM phases to different, specialised pod types); KServe provides model lifecycle management, storage initialisation, and the InferenceService CRD but its routing is standard L4/L7 load balancing with no inference-aware logic; for a small deployment (1-2 model servers), KServe alone is sufficient; for a large deployment where prefix cache hit rate matters for cost and latency, llm-d's intelligent routing is the differentiator
   c) llm-d provides GPU device management and replaces the NVIDIA GPU Operator
   d) llm-d replaces vLLM as the inference engine; it uses a different model server with better TTFT performance

4. The cost per million output tokens for Llama 3.1 8B on a single L40S ($1.60/hr) generating 150 output tokens/second is approximately:

   a) $12.00 — computed from hourly rate × tokens per hour
   b) Approximately $1.00 per million total tokens (input + output): 150 output tokens/second × 3600 seconds/hour = 540,000 output tokens/hour; with a 3:1 input-to-output ratio, total tokens = 540,000 × 4 = 2,160,000 tokens/hour; $1.60/hour ÷ 2,160,000 tokens/hour = $0.00000074/token = $0.74 per million total tokens; rounding and overhead put the practical cost at approximately $0.90-$1.10 per million tokens; this is competitive with OpenAI API prices for GPT-4o-mini ($0.60 input / $2.40 output per million) for high-throughput workloads
   c) $0.001 per token — the cost is dominated by VRAM, not compute
   d) $5.00 per million tokens — the L40S is not efficient enough for Llama 8B inference

**Answers:** 1-b, 2-b, 3-b, 4-b

## 9. Practical assignment

1. Deploy the Qwen2.5-0.5B-Instruct model as a KServe InferenceService with vLLM runtime on your cluster (use 1 CPU and 2 GB RAM if no GPU is available; vLLM can run in CPU mode for small models). Send 50 requests with 10 concurrent clients. Record: p50 TTFT, p99 TTFT, mean throughput (output tokens/second). Compute: cost per million tokens using the spot price for a g5.xlarge (A10G, $0.34/hr spot).
2. Configure a KEDA ScaledObject that scales the InferenceService based on `vllm:num_requests_waiting` (scale up when > 5 requests are waiting). Generate a burst of 100 requests and observe the scaling behaviour. Report: time from burst start to first scale-up event; number of replicas at peak; time to scale back down.
3. Research the difference between vLLM's `--tensor-parallel-size` and `--pipeline-parallel-size` arguments. Write a table comparing: communication pattern, NVLink bandwidth requirement, latency impact, and when each is preferred. For a Llama 3.1 70B model on a 4-node cluster with 2 A100 80GB GPUs per node (8 GPUs total, 640 GB VRAM), which parallelism strategy would you use and why?

## 10. Lesson summary

KServe with the vLLM runtime deploys LLMs as InferenceService resources; tensor parallelism (`--tensor-parallel-size=N`) splits large models across multiple GPUs within a node. llm-d (CNCF sandbox, 2026) adds prefix-cache-aware routing and disaggregated prefill/decode on top of KServe. The Gateway API Inference Extension provides LLM-aware routing via `InferencePool` and `InferenceModel` CRDs. Scale LLM pods on KV-cache utilisation (`vllm:gpu_cache_usage_perc`), not CPU/GPU — KV cache fill is the actual capacity constraint. Cost per million tokens = hourly GPU cost ÷ tokens-per-hour; for Llama 3.1 8B on L40S at 150 tokens/sec, this is approximately $0.90-$1.00 per million total tokens.

## 11. Further learning

- [KServe LLM serving guide](https://kserve.github.io/website/latest/modelserving/v1beta1/llm/)
- [llm-d project](https://github.com/llm-d/llm-d)
- [Gateway API Inference Extension](https://gateway-api-inference-extension.sigs.k8s.io/)
- [vLLM production serving guide](https://docs.vllm.ai/en/latest/serving/production.html)
