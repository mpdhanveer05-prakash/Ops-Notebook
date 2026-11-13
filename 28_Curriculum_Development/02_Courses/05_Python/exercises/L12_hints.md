# C05-L12 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: explore first</summary>

Start the mock (`bash serve-mock.sh start 8070` in the lab folder) and run `curl -s -H "Authorization: Bearer lab-token-123" "http://127.0.0.1:8070/orders?status=PENDING"`. Note the field names (`id`, `customer`, `items`, `created_at`) and that the list sits under the key `"items"`. Then try `curl -i -X DELETE ... /orders/1001` to see the `409` for a PAID order.
</details>

<details><summary>Hint 2: configuration</summary>

`token = os.environ.get("BREWBASE_TOKEN")`; if it is empty, print a message that does **not** include the value and `sys.exit(3)`. Build the timeout as `(3.05, float(os.environ.get("HTTP_READ_TIMEOUT", "10")))` once and pass it to every call.
</details>

<details><summary>Hint 3: one session, one place for the token</summary>

`with requests.Session() as session:` and `session.headers["Authorization"] = f"Bearer {token}"`. Use `session.get(..., params={"status": "PENDING"}, timeout=timeout)` so the library encodes the query.
</details>

<details><summary>Hint 4: statuses and exit codes</summary>

After the list call: `401` means exit 3; other 4xx/5xx raise via `raise_for_status()` and you map them to exit 2 in an `except requests.HTTPError`. For each `DELETE`, do **not** raise: look at `r.ok`; on failure read `r.json().get("error")` (guard against a non-JSON body with `except ValueError`) and count it as refused, then continue with the next order. Return 1 at the end if any were refused.
</details>

<details><summary>Hint 5: network failures</summary>

Wrap the whole block in `try/except (requests.ConnectionError, requests.Timeout)` and exit 2. `ConnectTimeout` is both a `ConnectionError` and a `Timeout`, and `ReadTimeout` is a `Timeout`, so this catches all four situations. Print the exception **type name**, not the whole exception, to avoid echoing URLs with secrets.
</details>

<details><summary>Hint 6: testing the timeout</summary>

Run a socket that accepts connections and never answers: `python3 -c "import socket,time; s=socket.socket(); s.bind(('127.0.0.1',8999)); s.listen(); time.sleep(120)"` in another terminal. Then `ORDERS_API_URL=http://127.0.0.1:8999 HTTP_READ_TIMEOUT=2 python3 stuck_orders.py; echo $?` should print the timeout message and `2` after about two seconds. Without a timeout in the code the command would hang.
</details>
