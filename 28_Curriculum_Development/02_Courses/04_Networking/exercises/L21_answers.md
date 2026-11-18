# L21 Knowledge Check — Answers

## Question 1
**Correct answer: B**
The fundamental mechanism is geographic proximity. By placing cache servers near users, the CDN eliminates the long round-trip to a distant origin server. HTTP/2, compression and TLS optimisations are separate improvements; the core CDN value is distance reduction.

## Question 2
**Correct answer: C**
`X-Cache-Status: HIT` means the edge node found the response in its local cache and served it without contacting the origin. The origin received zero requests for this response.

## Question 3
**Correct answer: C**
`s-maxage` is the shared-cache (CDN) TTL. It overrides `max-age` for CDNs. Browsers use `max-age` (3600 s = 1 hour). The CDN uses `s-maxage` (86400 s = 24 hours). The other options use invented headers that do not exist in the HTTP spec.

## Question 4
**Correct answer: C**
Without cache busting, long TTLs mean stale content cannot be updated until the TTL expires. By embedding a content hash in the filename, the URL changes whenever the content changes, creating a new cache key. The CDN fetches the new version on the first request; the old URL (with its long TTL) can remain cached and will never be served again because nobody requests it.

## Question 5
**Correct answer: D**
`private, no-store` tells all caches (browser and CDN) not to store the response. `private` prevents shared caches (CDNs, proxies) from storing it. `no-store` means do not store it anywhere, even temporarily. `no-cache` means cache it but always revalidate — not safe for personalised data. `s-maxage=0` might still cause some caches to store it briefly.

## Question 6
**Correct answer: B**
An origin shield is a central caching tier. Edge nodes that miss their local cache check the shield before going to the origin. This concentrates origin requests: instead of hundreds of edge nodes each requesting the same asset on a cache miss, only the shield requests it. The origin sees dramatically fewer requests.

## Question 7
**Correct answer: C**
When the CDN terminates TLS, the connection to the origin comes from the CDN's IP, not the client's. The CDN adds the `X-Forwarded-For` header with the original client's IP. The origin must be configured to read and log this header instead of the connection source IP.

## Question 8
**Correct answer: D**
`proxy_cache off` disables caching for the matching location entirely. `proxy_cache_bypass 1` bypasses the cache for reads but may still store responses. `proxy_cache_valid 0` is not a valid directive in this form. Setting the key to `none` is not a standard NGINX option.
