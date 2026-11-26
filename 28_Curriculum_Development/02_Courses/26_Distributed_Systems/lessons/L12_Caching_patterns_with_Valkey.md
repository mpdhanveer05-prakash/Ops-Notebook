---
id: C26-L12
title: "Caching patterns with Valkey"
course: C26
module: C26-M3
lesson_number: 12
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 130
---

## 1. Lesson introduction

Caching is the most impactful performance optimisation in distributed systems: a cache hit costs ~0.1ms; a database read costs ~1-10ms; an external API call costs 100-500ms. But caches introduce consistency problems — when is a cached value too stale? They also introduce failure modes — what happens when the cache is cold, or when it fills up? This lesson teaches the four standard caching patterns, the cache stampede problem, and how to operate Valkey (the Redis fork used throughout this course).

> **Note:** This course uses Valkey, the community fork of Redis created after Redis changed its license in 2024. Valkey is API-compatible with Redis and is the CNCF-recommended successor for self-hosted deployments.

## 2. Prerequisites

- C26-L05: Microservices, boundaries and communication styles
- C15-L09: Kubernetes ConfigMaps and Secrets (for Valkey configuration)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Implement cache-aside, read-through, write-through, and write-behind caching patterns
2. Diagnose and fix cache stampede (thundering herd) with TTL jitter and probabilistic early expiry
3. Configure Valkey with appropriate eviction policies and persistence for production
4. Choose the correct caching pattern for a given access pattern

## 4. Conceptual explanation

### Why Valkey, not Redis

Redis changed its license in 2024 from BSD to SSPL (Server Side Public License), making it non-open-source for cloud provider use. The Redis community forked Redis as **Valkey** under the BSD license. Valkey is maintained by the Linux Foundation and AWS, Google, and Alibaba among others. Valkey is API-compatible with Redis; all Redis clients (Python `redis`, Go `go-redis`, Java Jedis) work with Valkey without changes.

### The four caching patterns

**Cache-aside (lazy loading):**

The application manages the cache explicitly. On a read: check cache, if miss fetch from database, write to cache.

```python
def get_menu(store_id: int, valkey: Redis) -> dict:
    cache_key = f"menu:{store_id}"
    cached = valkey.get(cache_key)
    if cached:
        return json.loads(cached)                   # cache hit

    menu = db.execute(
        "SELECT * FROM menu_items WHERE store_id = %s", (store_id,)
    ).fetchall()

    valkey.setex(cache_key, 300, json.dumps(menu))  # cache for 5 minutes
    return menu
```

**Characteristics:**
- Cache only contains what was requested (no unused data)
- Cache miss is visible to the user (slower first request)
- Cache is resilient to failure: if Valkey is down, reads fall through to the database
- Application must handle cache invalidation explicitly

**Read-through:**

The cache fetches from the database on a miss. The application always talks to the cache layer.

```
Application → Cache → (miss) → Database
                         ↓
                    Cache stores result
```

The pattern is similar to cache-aside but the fetching logic lives in the cache layer, not the application. Used with dedicated caching libraries (e.g., Spring Cache, Django cache framework with custom backends).

**Write-through:**

Writes go to the cache and the database synchronously. The cache always has the latest data.

```python
def update_menu_item(store_id: int, item_id: int, price: float, valkey: Redis):
    # Write to database first
    db.execute(
        "UPDATE menu_items SET price = %s WHERE id = %s AND store_id = %s",
        (price, item_id, store_id)
    )

    # Immediately update the cache (synchronous)
    cache_key = f"menu:{store_id}"
    valkey.delete(cache_key)                # invalidate the full menu cache
    # OR rebuild the cache:
    # menu = db.execute("SELECT * FROM menu_items WHERE store_id = %s", (store_id,)).fetchall()
    # valkey.setex(cache_key, 300, json.dumps(menu))
```

**Write-behind (write-back):**

Writes go to the cache first; the cache asynchronously writes to the database in the background. Very low write latency but risk of data loss if the cache crashes before writing to the database. Rarely used for primary data stores; appropriate for metrics aggregation, analytics counters.

### Cache stampede (thundering herd)

When a hot cache key expires, multiple requests arrive simultaneously, all miss the cache, all hit the database simultaneously, causing a spike.

```
Time 0:   cache key expires
Time 0.001: 500 concurrent requests all call db.execute(SELECT...)
            → 500 simultaneous database queries
            → database connection pool exhausted
            → database overloaded
```

**Fix 1: TTL jitter**

Add random variation to TTL so keys don't expire simultaneously:

```python
import random

base_ttl = 300  # 5 minutes
jitter = random.randint(-30, 30)  # ± 30 seconds
valkey.setex(cache_key, base_ttl + jitter, json.dumps(data))
```

**Fix 2: Mutex (single-fetcher) pattern**

Only one request rebuilds the cache; others wait:

```python
import time

def get_menu_safe(store_id: int, valkey: Redis) -> dict:
    cache_key = f"menu:{store_id}"
    lock_key = f"lock:menu:{store_id}"

    cached = valkey.get(cache_key)
    if cached:
        return json.loads(cached)

    # Try to acquire the rebuild lock
    acquired = valkey.set(lock_key, "1", nx=True, ex=10)  # 10s lock TTL
    if not acquired:
        # Another request is rebuilding; wait and retry
        time.sleep(0.1)
        return get_menu_safe(store_id, valkey)  # retry

    try:
        menu = db.execute("SELECT * FROM menu_items WHERE store_id = %s", (store_id,)).fetchall()
        valkey.setex(cache_key, 300 + random.randint(-30, 30), json.dumps(menu))
        return menu
    finally:
        valkey.delete(lock_key)
```

**Fix 3: Probabilistic early expiry (XFetch)**

The XFetch algorithm starts refreshing the cache probabilistically before it expires, so the cache is rebuilt before it expires rather than after:

```python
import math
import time

def get_menu_xfetch(store_id: int, valkey: Redis, beta: float = 1.0) -> dict:
    cache_key = f"menu:{store_id}"
    result = valkey.get(cache_key)

    if result:
        cached = json.loads(result)
        remaining_ttl = valkey.ttl(cache_key)
        # XFetch: refresh early with probability proportional to remaining TTL
        if remaining_ttl > 0:
            fetch_time = cached.get("_fetch_time", 1)
            early = -fetch_time * beta * math.log(random.random())
            if early > remaining_ttl:
                pass  # fall through to rebuild
            else:
                return cached["data"]

    start = time.time()
    menu = db.execute("SELECT * FROM menu_items WHERE store_id = %s", (store_id,)).fetchall()
    fetch_time = time.time() - start

    payload = json.dumps({"data": menu, "_fetch_time": fetch_time})
    valkey.setex(cache_key, 300 + random.randint(-30, 30), payload)
    return menu
```

### Valkey eviction policies

When Valkey's memory limit is reached, it evicts keys based on the configured policy:

| Policy | Description | Use case |
|---|---|---|
| `noeviction` | Return error on write when memory full | Critical data, never evict |
| `allkeys-lru` | Evict least recently used keys | General caches |
| `volatile-lru` | Evict LRU keys with TTL set | Mixed TTL and no-TTL keys |
| `allkeys-lfu` | Evict least frequently used keys | Skewed access patterns (hot keys) |
| `volatile-ttl` | Evict keys with shortest TTL first | — |

For a pure cache (all keys have TTL), use `allkeys-lru` or `allkeys-lfu`. For a session store (some keys must not be evicted), use `volatile-lru`.

### Valkey persistence modes

| Mode | Description | Risk |
|---|---|---|
| None (cache only) | No persistence; all data lost on restart | Acceptable for pure caches |
| RDB snapshots | Periodic snapshots to disk | Up to `save_seconds` seconds of data loss |
| AOF (Append-Only File) | Log every write; replay on restart | Low data loss; slower writes |
| AOF + RDB | Both; use RDB for fast restart, AOF for durability | Recommended for session stores |

For a pure cache (all data is re-derivable from the database), no persistence is appropriate. For a session store or rate-limit counter store, AOF + RDB is recommended.

## 5. Architecture and working principles

```mermaid
graph TD
    OA["orders-api"]
    VALKEY["Valkey\n(menu cache, session store)"]
    PG["PostgreSQL"]

    OA -->|"GET menu:42 (hit)"| VALKEY
    OA -->|"GET menu:99 (miss)"| VALKEY
    OA -->|"SELECT * FROM menu_items WHERE store_id=99"| PG
    OA -->|"SETEX menu:99 300 ..."| VALKEY

    style VALKEY fill:#c62828,color:#fff
    style PG fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**Twitter's timeline cache (Memcached/Valkey):** Twitter's home timeline is computed from the user's follows' tweets. Computing it on every page load from the database would require dozens of database queries per request at Twitter scale. Twitter pre-computes and caches each user's timeline (up to 800 tweets) in Memcached. When a user tweets, their tweet is pushed (write-through) into each of their followers' timeline caches. This cache-aside read + write-through update gives sub-millisecond timeline load times. The tradeoff: celebrities with 100 million followers require writing to 100 million cache entries on every tweet — Twitter uses a fan-out-on-read strategy for celebrities' tweets instead.

**The Brewbase menu cache stampede:** Brewbase's menu endpoint was uncached during beta. When a marketing email sent 50,000 customers to the app simultaneously, all 50,000 requests hit the database in the first 10 seconds. PgBouncer exhausted connections; the database went to 100% CPU. The fix: cache-aside with TTL jitter, plus a Valkey circuit breaker (if Valkey latency > 100ms, bypass and read from DB directly).

## 7. Technical demonstration

```bash
# Run Valkey in Docker (not executed — lab reference)
# docker run -d --name valkey \
#   -p 6379:6379 \
#   -e VALKEY_ARGS="--maxmemory 256mb --maxmemory-policy allkeys-lru" \
#   valkey/valkey:8.0

# Connect to Valkey CLI
# docker exec -it valkey valkey-cli

# Basic key operations
# SET menu:42 '{"items": [...]}'
# EXPIRE menu:42 300          # 5 minute TTL
# TTL menu:42                 # check remaining TTL
# GET menu:42

# Check memory usage
# INFO memory
# MEMORY USAGE menu:42        # bytes used by this key

# Monitor commands in real time (dev only)
# MONITOR

# Check eviction stats
# INFO stats | grep evicted
```

## 8. Hands-on lab

**Lab C26-LAB12: Brewbase menu cache**

Setup: Brewbase orders-api + PostgreSQL + Valkey (single node) in Docker Compose.

1. Run the menu endpoint without cache. Use `wrk -t4 -c100 -d30s http://localhost:8000/menu/42` to load-test. Record p99 latency and database query count.
2. Implement cache-aside with a 5-minute TTL (no jitter). Re-run the load test. Record p99 latency and cache hit rate (`INFO stats | grep keyspace_hits`).
3. Demonstrate cache stampede: set a very short TTL (5 seconds), use `wrk` to hold load, and monitor PostgreSQL query rate with `pg_stat_statements`. Observe the spike when the TTL expires.
4. Fix with TTL jitter (±30 seconds) and re-run. Compare the query rate spike to step 3.
5. Configure Valkey with `maxmemory 10mb --maxmemory-policy allkeys-lru`. Load 1,000 menu items. Observe evictions in `INFO stats`. Verify that evicted keys are transparently re-fetched from the database (no errors).
6. Test Valkey failure: `docker stop valkey` during load. Verify that requests fall through to the database (no 500s). Restart Valkey. Verify cache is cold but begins filling.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using Redis (SSPL licensed) instead of Valkey | License compliance issues for self-hosted deployments | Use `valkey/valkey:8.0` image; all Redis clients are compatible |
| No TTL on cache keys | Cache grows unboundedly; memory fills up | Always set TTL on cached data; use `EXPIRE` or `SETEX` |
| Identical TTL for all keys | Cache stampede when all keys expire simultaneously | Add jitter: `random.randint(-30, 30)` seconds |
| Caching mutable data without invalidation | Stale data served after updates | On update: `DEL cache_key` then allow cache to refill on next read |
| `maxmemory` without `maxmemory-policy` | `noeviction` by default; writes fail when memory full | Set `maxmemory-policy allkeys-lru` for pure caches |
| Serialising objects with `pickle` to Valkey | pickle is not safe with untrusted data; language-specific | Use JSON serialisation for portability and safety |

## 10. Best practices

1. **Always set TTLs** — unbounded cache growth exhausts memory; every key should have a reasonable TTL.
2. **Add TTL jitter** — identical TTLs on related keys cause cache stampedes; add `random.randint(-30, 30)` seconds of jitter.
3. **Handle cache failure gracefully** — wrap Valkey calls in try/except; on exception, fall through to the database; never let a Valkey outage cause a service outage.
4. **Use `allkeys-lru` eviction for pure caches** — when all keys have TTLs and are re-derivable from the database, LRU eviction is appropriate and safe.
5. **Monitor hit rate and eviction rate** — `INFO stats` gives `keyspace_hits` and `evicted_keys`; a low hit rate means TTLs are too short or cache is undersized; high eviction rate means `maxmemory` is too small.

## 11. Knowledge check

1. Cache-aside differs from write-through in that:

   a) Cache-aside stores data in the application's local memory; write-through stores it in a remote cache
   b) With cache-aside, the cache is populated lazily on cache misses (the application fetches from the database and writes to the cache); with write-through, every write to the database also writes to the cache synchronously; cache-aside is simpler but means the first request after a cache miss or expiry hits the database; write-through keeps the cache current but requires the write path to also update the cache; write-through is preferred when you can predict which data will be read; cache-aside is preferred when access patterns are unpredictable
   c) Cache-aside uses TTLs for expiry; write-through uses explicit cache invalidation
   d) Write-through provides at-most-once delivery; cache-aside provides at-least-once

2. Cache stampede occurs when:

   a) The cache receives more requests than its configured `maxmemory` limit
   b) A popular cache key expires and many concurrent requests all miss the cache simultaneously, causing all of them to hit the database at the same time — this creates a spike load equal to the number of concurrent requests times the database query cost; it is especially damaging for keys with high concurrency (menu of a popular store, homepage content); fixes include TTL jitter (prevent simultaneous expiry), mutex locking (only one request rebuilds the cache), or probabilistic early expiry (XFetch: start refreshing before expiry)
   c) Two cache nodes receive conflicting writes for the same key
   d) The cache eviction policy removes keys that are still being actively served

3. Valkey replaced Redis as the recommended self-hosted cache because:

   a) Valkey has better performance characteristics than Redis for large data sets
   b) Redis changed its license from BSD to SSPL in 2024, making it non-open-source for cloud provider deployments; the community forked Redis as Valkey under the original BSD license; Valkey is maintained by the Linux Foundation with contributions from AWS, Google, and Alibaba; Valkey is API-compatible with Redis — all Redis clients (Python `redis`, Go `go-redis`, etc.) work with Valkey without code changes; for new deployments, Valkey is the CNCF-recommended successor for self-hosted Redis workloads
   c) Valkey supports clustering without requiring Redis Sentinel
   d) Valkey implements the RESP3 protocol; Redis only supports RESP2

4. The correct Valkey eviction policy for a pure cache (all keys are re-derivable from the database) is:

   a) `noeviction` — to ensure no data is lost when memory fills up
   b) `allkeys-lru` — evicts the least recently used key when memory fills up; for a pure cache, every key is re-derivable from the database, so eviction of any key is acceptable (the next read will re-populate it); LRU eviction keeps the most recently accessed data in cache (the most likely to be re-requested); `noeviction` would cause writes to fail when memory fills up; `volatile-lru` would skip keys without TTL, but all cache keys should have TTLs; `allkeys-lru` is the most appropriate for a pure cache workload
   c) `volatile-ttl` — evict the key with the shortest remaining TTL first
   d) `allkeys-random` — evict a random key; equally likely to evict hot and cold data

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Implement a session store for Brewbase using Valkey: (a) user login stores a session token (UUID) in Valkey with a 24-hour TTL; (b) each API request validates the session token against Valkey; (c) logout deletes the session token; (d) configure `maxmemory-policy volatile-lru` (sessions must not be evicted while active; use `PERSIST` for active sessions and TTL for expired ones). Test: login, make 10 API calls, logout, verify subsequent calls fail.
2. Implement the XFetch probabilistic early expiry algorithm for Brewbase's menu cache. Compare it to TTL jitter under a load test: use `wrk` and measure the maximum database query spike during cache expiry for both approaches.
3. Research Valkey Cluster mode (horizontal sharding). How does consistent hashing work in Valkey Cluster? What is a hash slot? How many hash slots does Valkey Cluster use? What happens to in-flight requests during a cluster failover? For Brewbase at national scale (5 million active sessions), is a single Valkey node sufficient or is Valkey Cluster needed? Justify with memory arithmetic.

## 13. Lesson summary

Caching reduces read latency from milliseconds (database) to microseconds (cache). Cache-aside (lazy loading) is the most common pattern: check cache, miss → fetch from database → write to cache. Write-through keeps cache current by updating on every write. Cache stampede occurs when a popular key expires and many requests all miss simultaneously — fix with TTL jitter (prevent simultaneous expiry) or mutex locking (single rebuilder). Valkey is the BSD-licensed community fork of Redis, API-compatible with all Redis clients, and the CNCF-recommended successor for self-hosted deployments. Configure `maxmemory` with `allkeys-lru` for pure caches; handle Valkey failures by falling through to the database.

## 14. Further learning

- [Valkey documentation](https://valkey.io/docs/)
- [Redis to Valkey migration guide](https://valkey.io/topics/migration/)
- [Caching Strategies — AWS Architecture Blog](https://aws.amazon.com/caching/best-practices/)
- [An Analysis of Facebook Photo Caching — SOSP 2013](https://www.usenix.org/conference/atc13/technical-sessions/presentation/nishtala)
