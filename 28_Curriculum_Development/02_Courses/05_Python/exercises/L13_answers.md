# C05-L13 Knowledge check: answers

1. It collects **100** of the 120 items (verified by running the loop on three stub pages of 50, 50 and 20). Page 1 and page 2 have a `next_cursor`, so the loop body adds them; page 3 is the last, its `next_cursor` is `None`, so the `while` condition is false and the loop ends **before** page 3's items are added. The classic last-page off-by-one: the code decides whether to continue before using the page it already holds. One-line fix: add `items.extend(page["items"])` after the loop (or restructure as `while True: items.extend(page["items"]); if not page["next_cursor"]: break; page = get_page(page["next_cursor"])`).

2. Request `https://api.example/items?page=3`. In `requests` the parsed header is `resp.links`: `resp.links["next"]["url"]`, or `resp.links.get("next", {}).get("url")` which gives `None` when there is no next link. You have reached the last page when the response has **no** `rel="next"` entry in its `Link` header (a `rel="last"` link may still be present on earlier pages and just says where the end is).

3. Items shift when the list changes between requests: an insertion at the front makes the next page repeat an item (a duplicate); a deletion makes the next page skip one (a gap). Also, large offsets are slow for the server, and the client does arithmetic that can be wrong at the edges. Cursor pagination (or Link-header pagination, which usually wraps a cursor) avoids them because the server continues after a specific item.

4. (c). `429` means "too many requests"; `Retry-After: 30` tells you to wait about 30 seconds and then repeat the same request. (a) hammers the server and ignores its instruction, (b) loses data silently, (d) is unrelated and unsafe.

5. Delays without jitter: attempt 1 = 0.5 s, 2 = 1 s, 3 = 2 s, 4 = 4 s, 5 = 8 s capped to 4 s, so `[0.5, 1, 2, 4, 4]`. Jitter randomises each wait so that many clients that failed at the same moment do not all retry at the same moment (a synchronised retry storm). A retry budget (a maximum number of retries or a maximum total time) protects against a job that retries a long-dead dependency for hours, and against making an overload worse.

6. `GET /reports/7`, `PUT /orders/12` and `DELETE /orders/12` are idempotent and can be retried (the second `DELETE` might answer `404` or `409`, but it changes nothing further). `POST /payments` needs an idempotency key (generated once and reused for every attempt) or a lookup before repeating. The unknown outcome problem: after a timeout or a lost reply the client cannot tell whether the server processed the request. Repeating a non-idempotent request may do the action twice; not repeating it may leave it undone.

7. Retry: **429** (after `Retry-After`), **502** and **503** (with backoff). Raise immediately: **400** (bad request), **401** (bad credentials), **404** (not found) and **409** (conflict): they will fail the same way again, so retries only waste budget. (A 401 sometimes warrants refreshing a token once; that is a different step from blind retry.)

8. For example:

   ```python
   def iter_pages(get, first_url):
       url = first_url
       while url:
           items, url = get(url)          # use the page first, then follow the link
           yield from items

   def test_last_short_page_included():
       pages = {"p1": ([1, 2, 3], "p2"), "p2": ([4, 5, 6], "p3"), "p3": ([7], None)}
       calls = []
       def get(url):
           calls.append(url)
           return pages[url]
       assert list(iter_pages(get, "p1")) == [1, 2, 3, 4, 5, 6, 7]
       assert calls == ["p1", "p2", "p3"]
   ```

   (Both this test and a laziness test were run with pytest and pass.)

9. It is a defect because the job did not do its work and reported success: downstream systems use partial data as if it were complete (a dashboard shows stale or short numbers) and nothing alerts. It should log the cause, stop, and exit non-zero (for example 2, "could not complete"), without presenting the partial result as the report; at most it may write the partial result to a clearly named separate file.

10. It logs `session.headers`, which contains the `Authorization: Bearer ...` token (and the URL might contain secrets), so the secret lands in a log that many people and systems can read. Fix: log only non-secret facts: `log.info("GET %s -> %d in %.2f s", path, status, elapsed)`, with secret query parameters removed from the URL. A redaction `logging.Filter` is a useful second line of defence, not a replacement. If the token was already logged, revoke it.
