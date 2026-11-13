# C05-L13 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: Part A, the shape of the generator</summary>

```text
while url:
    fetch the page, raise_for_status
    yield every item of the page          <- before anything else
    url = the rel="next" URL, or None
```

`resp.links` is a dict; with no next link `resp.links.get("next", {}).get("url")` is `None` and the `while` ends. Because the next URL already contains its query string, pass `params` only on the first request.
</details>

<details><summary>Hint 2: Part A, the fake session</summary>

A fake needs only a `get(url, params=None, timeout=None)` method that returns an object with `raise_for_status()`, `json()` and a `links` attribute (a dict such as `{"next": {"url": "...", "rel": "next"}}`, or `{}`). Build pages in a helper `make([10, 10, 3])` that links page 1 to 2 to 3, and record the calls in a list so a test can assert how many pages were fetched.
</details>

<details><summary>Hint 3: Part A, the edge cases</summary>

Write one test per case from the task: three pages; short last page; last page the same size as the others; a single page; an empty page; laziness. For laziness, call `next(iter(link_pages(...)))` and assert only one call was recorded: a generator does not run until it is asked for an item.
</details>

<details><summary>Hint 4: Part B, reuse a retrying request</summary>

Do not write the retry loop twice. Copy the `ApiClient` from section 7.5 into the folder (or write your own: retry only 429, 502, 503, 504 and network errors; `Retry-After` first, else `0.25 * 2 ** attempt` multiplied by a random factor between 0.5 and 1; at most 5 attempts). Then `client.paginate("/items")` is already a generator over the cursor pages.
</details>

<details><summary>Hint 5: Part B, the request budget</summary>

You need a counter of **all** requests, including retries. One way: wrap `client.session.request` with a function that increments a counter and raises `GaveUp` when it passes `--max-requests`; catch `GaveUp` around the loop, print `INCOMPLETE - ...` and `sys.exit(2)` **before** printing any report line.
</details>

<details><summary>Hint 6: Part B, reconciling</summary>

After the loop, `GET {base}/_truth` returns `{"count": n}` (no token needed). Compare it with the number of items you counted while streaming. Count items in the loop (`total += 1`); do not build a list just to call `len`.
</details>

<details><summary>Hint 7: checking the storm counters</summary>

`curl -s http://127.0.0.1:8130/_stats` shows `requests`, `429`, `503` and `violations`. `violations` must be `0` after a run. Restart the mock with a new `--seed` between runs, because the counters and the failure sequence belong to one mock process.
</details>
