# C05-L12 Knowledge check: answers

1. `requests.get` returns a response for **any** status. When the token expired the server answered `401` with a body such as `{"error": "..."}`, which has no `items` key, so `r.json()["items"]` raised `KeyError`. The failure surfaced where the data was used, not where it went wrong. Minimal fix: check the status before using the body, with `r.raise_for_status()` (or `if not r.ok:` and raise your own exception that includes the server's message). Better, do that once in a `_request` method so every endpoint is covered.

2. `GET` (safe and idempotent) can be repeated. `PUT /orders/1002` and `DELETE /orders/1002` are idempotent by definition: doing them twice leaves the same state as once (the second `DELETE` may answer `404` or `409`, but nothing extra happens). `POST /orders` is not idempotent: repeating it can create a second order. A timeout does not tell you whether the server processed the request, so a client may retry the first three after a timeout but must not blindly retry the `POST` (C05-L13 shows idempotency keys as the fix).

3. (d). `requests` has no default timeout; the call can wait indefinitely. (`httpx` defaults to 5 seconds; `urllib.request.urlopen` also has no default.)

4. The connect timeout limits how long the client waits for the TCP (and TLS) connection to be established; failure raises `ConnectTimeout`. The read timeout limits how long the client waits for the server to send data (between bytes, not for the whole response); failure raises `ReadTimeout`. In requests: `timeout=(3.05, 10)`.

5. The client should raise an `InvalidRequest` (a subclass of your base client error), it should **not** retry (the same request will fail the same way), and the message must include the method, path, status and the server's details: `POST /orders -> 422: validation failed: items[0].qty: must be an integer from 1 to 20`. Then whoever reads the log knows which field to fix without reproducing the call.

6. `Authorization: Basic YW5hOnBhNTU=`. The value is the base64 of `ana:pa55`; `base64.b64decode("YW5hOnBhNTU=")` returns `b'ana:pa55'`. Base64 is a reversible encoding, not encryption, so over plain `http://` anyone on the network path can read the password. Basic auth is acceptable only inside TLS.

7. `verify=False` switches off certificate verification, so the script would accept any server that answers, including an attacker in the middle, and send the token to it. Correct alternatives: point `verify` at the company CA certificate (`verify="/path/to/company-ca.pem"`); set `REQUESTS_CA_BUNDLE` to that file for the whole environment; install the CA into the system trust store; or fix the server (correct hostname, complete certificate chain).

8. For example:

   ```python
   r = requests.post(f"{BASE}/orders", json=payload, timeout=(3.05, 10),
                     headers={"Authorization": f"Bearer {os.environ['BREWBASE_TOKEN']}"})
   r.raise_for_status(); assert r.status_code == 201
   ```

   `json=` serialises the dictionary and sets the content type; `raise_for_status()` turns 4xx/5xx into an exception; the assertion (or an `if`) confirms it was a creation. (A client class with `_request` would do the status handling for you.)

9. `data={"customer": "x"}` sends a form-encoded body (`customer=x`, `Content-Type: application/x-www-form-urlencoded`). A JSON API cannot parse that and usually answers `400` or `422` ("Content-Type must be application/json"). Use `json=payload`, which serialises the dictionary and sets `Content-Type: application/json`.

10. Never log: the token or any `Authorization` header, passwords or full URLs containing credentials or `?token=`, and request or response bodies that may hold personal data or secrets. Safe and useful: the method and path (without secrets), the status code, the duration, a request or correlation id, the attempt number, and the exception type with the server's error message.
