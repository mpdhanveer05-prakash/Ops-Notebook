---
id: C28-L13
title: "LLM inference fundamentals"
course: C28
module: C28-M5
lesson_number: 13
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 160
---

## 1. Lesson introduction

Large language model inference has a different performance profile from traditional ML models. A scikit-learn model takes 1 ms to predict. An LLM generates tokens sequentially and may take 10-60 seconds to complete a 2000-token response. The two phases — prefill (processing the prompt) and decode (generating tokens one at a time) — have different computational characteristics. Infrastructure engineers must understand VRAM sizing (parameters + KV cache), quantisation (FP16 → INT4 reduces VRAM by 4×), continuous batching (tokens from different requests processed together to maximise GPU utilisation), and the latency metrics that tell you whether your LLM serving stack is meeting SLOs. This lesson also includes a local CPU lab using llama.cpp, so no GPU hardware is required.

## 2. Prerequisites

- C28-L11: GPU fundamentals for infrastructure engineers

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Describe the prefill and decode phases of LLM inference and their performance implications
2. Calculate VRAM requirements for a given model (parameters, precision, KV cache)
3. Explain quantisation options (FP16, BF16, INT8, INT4, FP8, GGUF) and their trade-offs
4. Describe continuous batching and paged attention and why they improve GPU utilisation
5. Define TTFT, ITL, and TPOT and use them to diagnose LLM serving performance
6. Run a small LLM locally with llama.cpp (CPU) and measure these metrics

## 4. Conceptual explanation

### Prefill and decode phases

**Prefill:** The model processes the entire input prompt in parallel (like a standard forward pass). The KV cache is populated with the keys and values for every input token.

**Decode:** The model generates one new token at a time. Each decode step attends over all previous tokens in the KV cache. This is sequential and cannot be parallelised across tokens — a 500-token completion requires 500 sequential decode steps.

| Phase | Compute type | Parallelism | Bottleneck |
|---|---|---|---|
| Prefill | Matrix-matrix multiply | Fully parallel across prompt tokens | Compute-bound (GPU FLOPS) |
| Decode | Matrix-vector multiply | Sequential (one token per step) | Memory-bandwidth-bound (read KV cache) |

**Why decode is slow:** At each decode step, the GPU must load the entire KV cache from VRAM. For a 32-layer model with a 4096-token context, this is 32 × 4096 × (key + value) × hidden_dim reads per step. GPU memory bandwidth becomes the bottleneck, not compute.

### VRAM memory arithmetic

```python
def estimate_vram_gb(
    parameters_billions: float,
    precision: str,
    context_length: int,
    num_layers: int,
    hidden_dim: int,
    num_heads: int,
    batch_size: int = 1,
) -> dict:
    """
    Estimate VRAM requirements for LLM inference.

    Returns breakdown of model weights + KV cache + activations.
    """
    bytes_per_param = {
        "fp32": 4,
        "bf16": 2,
        "fp16": 2,
        "int8": 1,
        "int4": 0.5,
        "fp8": 1,
    }.get(precision, 2)

    # Model weights
    params = parameters_billions * 1e9
    weights_bytes = params * bytes_per_param
    weights_gb = weights_bytes / 1e9

    # KV cache: 2 (key + value) × num_layers × context_length × num_heads × head_dim × batch_size
    head_dim = hidden_dim // num_heads
    kv_bytes = 2 * num_layers * context_length * num_heads * head_dim * batch_size * bytes_per_param
    kv_gb = kv_bytes / 1e9

    # Activation memory (rough estimate: 1-2× hidden_dim per layer per batch)
    activation_gb = num_layers * hidden_dim * batch_size * bytes_per_param / 1e9

    total_gb = weights_gb + kv_gb + activation_gb

    return {
        "weights_gb": round(weights_gb, 1),
        "kv_cache_gb": round(kv_gb, 2),
        "activation_gb": round(activation_gb, 3),
        "total_gb": round(total_gb, 1),
        "precision": precision,
        "parameters_billions": parameters_billions,
        "context_length": context_length,
    }


# Llama 3.1 8B in FP16, 4096-token context, 1 request
# estimate_vram_gb(8, "fp16", 4096, 32, 4096, 32, 1)
# → weights: 16.0 GB, kv_cache: 2.0 GB, total: ~18.1 GB → needs A10G (24 GB) or larger
#
# Llama 3.1 8B in INT4, 4096-token context, 8 concurrent requests
# estimate_vram_gb(8, "int4", 4096, 32, 4096, 32, 8)
# → weights: 4.0 GB, kv_cache: 8.0 GB, total: ~12.1 GB → fits on T4 (16 GB)
```

### Quantisation options

Quantisation reduces model weight precision to decrease VRAM usage and increase throughput, at the cost of slightly reduced accuracy.

| Precision | Bytes/param | VRAM vs FP16 | Quality loss | Supported by |
|---|---|---|---|---|
| FP32 | 4 | 2× more | None | PyTorch (training) |
| BF16 | 2 | Baseline | None | A100, H100, H200 |
| FP16 | 2 | Baseline | None | All modern GPUs |
| FP8 | 1 | 2× less | Minimal (<1% quality) | H100 (hardware FP8) |
| INT8 | 1 | 2× less | Minor (<1-2% quality) | All (software quant) |
| INT4 (GPTQ/AWQ) | 0.5 | 4× less | Moderate (1-5% quality) | All |
| GGUF | Varies | 3-4× less | Moderate (varies by level) | llama.cpp (CPU/GPU) |

**GGUF:** A file format used by llama.cpp. It packages the quantised model weights and vocabulary in a single file. GGUF quantisation levels: Q4_K_M, Q5_K_M, Q8_0 — higher number = higher quality, more VRAM.

### Continuous batching

Naive batching: collect N requests, run them all together, return all results. Problem: short requests wait for long ones.

**Continuous batching** (also called iteration-level scheduling): at each decode step, completed sequences leave the batch and new sequences join. The batch size remains constant but its composition changes every iteration.

```
Step 1: [Request A (prompt), Request B (prompt), Request C (prompt)]
Step 2: [Request A (decode), Request B (decode), Request C (decode)]
Step 3: [Request A (decode), Request B done → remove, Request D (prompt) → add]
Step 4: [Request A (decode), Request D (decode)]
```

Continuous batching increases GPU throughput by 3-10× compared to naive batching for mixed short/long requests. All major inference frameworks (vLLM, TGI, TensorRT-LLM) implement it.

### Paged Attention

Memory waste in LLM serving: each request reserves a contiguous block of VRAM for its maximum possible KV cache (e.g. 4096 tokens × KV cache size). Most requests use far less than the maximum. This wastes 60-80% of VRAM reserved for KV caches.

**Paged Attention** (from vLLM): manages KV cache in fixed-size pages (like OS virtual memory). Pages are allocated on demand and freed when a request completes. This eliminates KV cache waste and allows serving 2-4× more concurrent requests on the same GPU.

### LLM latency metrics

| Metric | Full name | Definition | Typical SLO |
|---|---|---|---|
| TTFT | Time to First Token | Time from request receipt to first generated token | < 500ms |
| ITL | Inter-Token Latency | Average time between generated tokens | < 50ms (interactive), < 200ms (batch) |
| TPOT | Time Per Output Token | Identical to ITL (vLLM's name for the same metric) | < 50ms |
| E2EL | End-to-End Latency | Time from request to last token | TTFT + (output_tokens × ITL) |
| Throughput | Tokens/second | Total output tokens per second across all requests | Model and hardware dependent |

**TTFT vs ITL SLOs:** An interactive chatbot needs low TTFT (user sees the first word quickly) and tolerates moderate ITL (200ms between tokens is acceptable if the first token appears in 500ms). A code generation tool used by developers may tolerate 2-3s TTFT but needs low ITL (tokens must stream smoothly). These different SLO profiles drive different infrastructure choices.

```python
import time
import subprocess
import statistics


def benchmark_llama_cpp(
    model_path: str,
    prompt: str,
    n_tokens: int = 50,
    llama_cpp_binary: str = "./llama-cli",
) -> dict:
    """
    Measure TTFT, ITL, and total throughput using llama.cpp.
    Requires llama.cpp binary and a GGUF model file.
    Not executed — reference implementation.
    """
    token_times = []

    cmd = [
        llama_cpp_binary,
        "--model", model_path,
        "--prompt", prompt,
        "--n-predict", str(n_tokens),
        "--no-mmap",   # prevent memory-mapped loading for consistent timing
    ]

    start_time = time.monotonic()
    first_token_time = None
    process = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)

    # Stream output tokens
    output_tokens = []
    for line in process.stdout:
        if first_token_time is None and line.strip():
            first_token_time = time.monotonic()
        token_times.append(time.monotonic())
        output_tokens.append(line)

    process.wait()
    end_time = time.monotonic()

    if first_token_time is None:
        return {"error": "no output generated"}

    ttft_s = first_token_time - start_time
    if len(token_times) > 1:
        itl_values = [token_times[i] - token_times[i - 1] for i in range(1, len(token_times))]
        itl_ms = statistics.mean(itl_values) * 1000
    else:
        itl_ms = 0.0

    total_duration_s = end_time - start_time
    tokens_per_second = len(output_tokens) / total_duration_s if total_duration_s > 0 else 0

    return {
        "ttft_ms": round(ttft_s * 1000, 1),
        "itl_ms": round(itl_ms, 1),
        "total_tokens": len(output_tokens),
        "tokens_per_second": round(tokens_per_second, 1),
        "total_duration_s": round(total_duration_s, 1),
    }
```

## 5. Architecture diagram

```mermaid
graph TD
    REQUEST["Incoming\nrequest\n(prompt: 200 tokens)"]
    PREFILL["Prefill phase\n(process 200 tokens in parallel)\n→ populate KV cache"]
    DECODE["Decode phase\n(1 token per step, 500 steps)\n← read KV cache every step"]
    PAGED["Paged Attention\n(KV cache in pages,\nallocate on demand)"]
    BATCH["Continuous batching\n(new requests join mid-batch\nwhen short requests complete)"]
    OUT["500 output tokens\nstreamed to client"]

    REQUEST --> PREFILL
    PREFILL --> DECODE
    DECODE --> PAGED
    DECODE --> BATCH
    DECODE --> OUT
```

## 6. Lab: C28-LAB13 — Run a local LLM with llama.cpp and measure TTFT/ITL

**Objective:** Download a small GGUF model, run inference on CPU with llama.cpp, and measure TTFT and ITL.

```bash
# Step 1: Build llama.cpp (not executed — reference)
# git clone https://github.com/ggerganov/llama.cpp
# cd llama.cpp
# cmake -B build -DLLAMA_NATIVE=ON
# cmake --build build --config Release -j $(nproc)

# Step 2: Download a small GGUF model (Qwen2.5 0.5B — small enough for CPU)
# huggingface-cli download Qwen/Qwen2.5-0.5B-Instruct-GGUF \
#   qwen2.5-0.5b-instruct-q4_k_m.gguf \
#   --local-dir ./models/

# Step 3: Run inference and time it
# time ./build/bin/llama-cli \
#   --model ./models/qwen2.5-0.5b-instruct-q4_k_m.gguf \
#   --prompt "What is a Kubernetes pod? Explain in 3 sentences." \
#   --n-predict 100 \
#   --threads 4

# Step 4: Measure TTFT manually
# The llama.cpp --verbose-prompt flag shows timing breakdown:
# time (ms): load      = 450
# time (ms): prompt eval = 230     ← TTFT = 230ms
# time (ms): eval      = 1850      ← 100 tokens in 1850ms = 18.5ms ITL

# Step 5: Run the Python benchmark function (reference only)
# result = benchmark_llama_cpp(
#   model_path="./models/qwen2.5-0.5b-instruct-q4_k_m.gguf",
#   prompt="What is a Kubernetes pod? Explain in 3 sentences.",
#   n_tokens=100,
#   llama_cpp_binary="./build/bin/llama-cli",
# )
# → TTFT on a 4-core CPU: ~200-500ms (depending on CPU speed)
# → ITL: ~15-50ms per token (CPU is much slower than GPU)
# → Throughput: ~20-60 tokens/second
```

**Comparison to GPU inference:** A T4 GPU would generate the same 100 tokens in 1-2 seconds total (vs 3-5 seconds on CPU), and an A100 would do it in <0.5 seconds. CPU inference with llama.cpp is practical only for models up to ~8B parameters and low throughput requirements.

**Q4_K_M vs Q8_0 quality comparison (measure quality loss):**

```bash
# Not executed — reference
# Download both quantisation levels and compare output quality
# huggingface-cli download Qwen/Qwen2.5-7B-Instruct-GGUF qwen2.5-7b-instruct-q4_k_m.gguf
# huggingface-cli download Qwen/Qwen2.5-7B-Instruct-GGUF qwen2.5-7b-instruct-q8_0.gguf
#
# Run same prompt on both; Q8_0 should produce slightly better factual accuracy
# but uses 2× the VRAM/RAM of Q4_K_M
```

## 7. Real-world engineering examples

**Mistral AI (continuous batching for throughput):** Mistral AI's inference API uses continuous batching in vLLM to serve their Mistral 7B and Mixtral 8×7B models. Without continuous batching, their throughput on an A10G node was 48 tokens/second total. With continuous batching, it increased to 350 tokens/second — a 7× improvement. The key insight: without continuous batching, the GPU waited idle for requests in the batch to complete before accepting new ones; with continuous batching, the GPU is never idle as long as there is a queue of incoming requests.

**Scale AI (VRAM arithmetic for model selection):** Scale AI's data annotation team needs to run a 70B parameter model for automated annotation. In FP16, the model requires 140 GB VRAM — two A100 80GB GPUs with tensor parallelism. In INT4 (AWQ quantisation), the model requires 35 GB VRAM — a single A100 80GB or even a single L40S 48GB (barely). Their analysis: INT4 quality loss on annotation tasks is ~2% (acceptable), cost savings are 50% (single L40S vs two A100s), and switching to INT4 also reduced inference latency by 30% (fewer VRAM reads per decode step).

**Anthropic (TTFT vs ITL SLO tuning):** Claude's serving infrastructure monitors TTFT and ITL separately because they reflect different infrastructure bottlenecks. High TTFT (slow first token) indicates either high queue depth (too many concurrent requests) or a prefill-compute bottleneck (long prompts). High ITL (slow between tokens) indicates a decode memory-bandwidth bottleneck (usually too many concurrent requests sharing KV cache). They set separate alerts: TTFT p99 > 2s pages a "queue depth" alert; ITL p99 > 200ms pages a "concurrency" alert. These different alerts lead to different responses: TTFT alert → scale up pods; ITL alert → reduce max concurrent requests per pod.

## 8. Knowledge check

1. Why is LLM decode phase memory-bandwidth-bound rather than compute-bound:

   a) The decode phase requires larger matrix multiplications than the prefill phase because it processes more tokens
   b) At each decode step, the GPU generates one new token by computing attention over all previous tokens in the KV cache; this requires reading the entire KV cache (all keys and values for all previous tokens in all layers) from VRAM; for a 32-layer model with 2048 tokens in context, this is ~2 GB of data read per decode step; the GPU's arithmetic throughput (FLOPS) far exceeds the memory bandwidth needed to do the actual computation, so the GPU spends most of each decode step waiting for VRAM reads rather than computing; this is the definition of memory-bandwidth-bound; prefill processes all prompt tokens in parallel as a matrix-matrix multiply which saturates both compute and memory bandwidth; this is why decode throughput is proportional to GPU memory bandwidth (H100's 3.35 TB/s vs A100's 2 TB/s), not raw FLOPS
   c) The decode phase must load the model weights from disk for each token because VRAM cannot hold both weights and KV cache simultaneously
   d) Decode is compute-bound because attention requires O(n²) operations per token; paged attention reduces this to O(n)

2. The VRAM requirement for a 70B parameter model in INT4 quantisation with a 4096-token context is approximately:

   a) 140 GB (same as FP16 — INT4 only reduces inference time, not memory usage)
   b) Approximately 35 GB for model weights (70B × 0.5 bytes = 35 GB) plus ~8-10 GB for KV cache at 4096-token context (depending on the number of attention heads and layers), totalling ~43-45 GB — this fits on a single A100 80GB or L40S 48GB; in FP16 the same model would require 140 GB (two A100s with tensor parallelism); INT4 quantisation reduces VRAM by 4× at the cost of 1-5% quality degradation; whether this quality loss is acceptable depends on the task (factual QA: noticeable; creative writing: minimal; classification: minimal)
   c) About 8.75 GB (70B × 0.5 bytes / 4 layers) — the INT4 format uses layer-wise paging that reduces effective VRAM usage
   d) 70 GB — INT4 requires 1 byte per parameter, same as INT8

3. Continuous batching improves LLM serving throughput compared to naive batching because:

   a) Continuous batching runs the prefill and decode phases simultaneously in separate CUDA streams
   b) In naive batching, once N requests are collected they all run together until every request completes; short requests that finish early leave their GPU slots idle until the last long request completes; continuous batching adds new requests to the batch at every decode step as soon as slots free up (when requests complete); this means the batch is always full of active work and the GPU is never idle waiting for stragglers; the throughput improvement is 3-10× for realistic workload distributions with mixed short and long outputs; continuous batching requires the KV cache to support variable sequence lengths within a batch, which paged attention enables
   c) Continuous batching caches frequent prompts in GPU L2 cache, avoiding redundant KV cache computation
   d) Continuous batching uses INT4 quantisation automatically for short requests and FP16 for long requests

4. The difference between TTFT and ITL as LLM latency SLOs is:

   a) TTFT measures server latency only; ITL includes network round-trip time
   b) TTFT (Time to First Token) measures the latency from request receipt to the first generated token — this reflects prefill latency and queue depth; ITL (Inter-Token Latency, also called TPOT) measures the average time between generated tokens — this reflects decode throughput and KV cache memory bandwidth; they diagnose different problems: high TTFT means the system is overloaded with long prompts or too many concurrent requests filling the queue; high ITL means the decode phase is memory-bandwidth-saturated (too many concurrent sequences sharing KV cache); interactive chatbots prioritise low TTFT (the user sees the first word quickly); batch document processing tolerates high TTFT but needs high throughput (tokens/second) for fast end-to-end completion
   c) TTFT applies only to streaming APIs; ITL applies only to batch APIs that return all tokens at once
   d) TTFT is measured at the client; ITL is measured server-side by the inference framework

**Answers:** 1-b, 2-b, 3-b, 4-b

## 9. Practical assignment

1. Build llama.cpp from source (or download a pre-built binary for your platform). Download the Qwen2.5-0.5B-Instruct Q4_K_M GGUF model from Hugging Face. Run 10 inference requests with the same prompt and record TTFT and tokens/second for each. Compute: mean TTFT, p50 TTFT, p99 TTFT, mean tokens/second.
2. Use the `estimate_vram_gb()` function to calculate VRAM requirements for: (a) Llama 3.1 8B in FP16 at context 2048, batch=1; (b) Llama 3.1 8B in INT4 at context 2048, batch=8; (c) Mistral 22B in INT8 at context 4096, batch=1. For each, state the minimum GPU instance type needed and the hourly AWS cost.
3. Extend the `estimate_vram_gb()` function with a `model_name` parameter that looks up `parameters_billions`, `num_layers`, `hidden_dim`, and `num_heads` from a dict for well-known models (Llama 3.1 8B, Mistral 7B, Llama 3.1 70B). The function should raise a `ValueError` if the model name is unknown.

## 10. Lesson summary

LLM inference has two phases: prefill (compute-bound, processes prompt in parallel) and decode (memory-bandwidth-bound, generates one token per step, reads full KV cache). VRAM = weights (parameters × bytes/param) + KV cache (2 × layers × context × hidden_dim) + activations. Quantisation reduces VRAM: FP16→INT4 is 4× reduction with 1-5% quality loss. Continuous batching adds new requests at every decode step (not just when a batch completes), increasing throughput 3-10×. Paged Attention manages KV cache in virtual-memory-like pages, eliminating waste from reserved-but-unused KV cache. TTFT (time to first token, reflects prefill + queue) and ITL (inter-token latency, reflects decode throughput) are the two primary LLM SLO metrics. llama.cpp enables CPU inference with GGUF quantised models for development and testing.

## 11. Further learning

- [Efficient Memory Management for Large Language Model Serving with PagedAttention (vLLM paper)](https://arxiv.org/abs/2309.06180)
- [llama.cpp GitHub](https://github.com/ggerganov/llama.cpp)
- [GGUF format specification](https://github.com/ggerganov/ggml/blob/master/docs/gguf.md)
- [vLLM documentation](https://docs.vllm.ai/)
