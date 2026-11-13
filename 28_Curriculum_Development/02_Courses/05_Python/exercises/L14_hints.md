# C05-L14 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: the bytes to sign</summary>

`with open(path, "rb") as f: body = f.read()`. Send that same `body` with `requests.post(url, data=body, headers=...)`. Do **not** use `json=` (it would serialise again and the bytes could differ from what you signed) and do not read the file as text.
</details>

<details><summary>Hint 2: the signature</summary>

`"sha256=" + hmac.new(secret.encode(), body, hashlib.sha256).hexdigest()`. Compare your output for the body `Hello, World!` and the secret `It's a Secret to Everybody` with the value in the lesson (`757107ea...3e17`) to check your implementation before touching the network.
</details>

<details><summary>Hint 3: the delivery id</summary>

Create it once, **before** the retry loop: `delivery = args.delivery or str(uuid.uuid4())`. Put it in the headers dictionary that the loop reuses. If you create it inside the loop, every retry looks like a new event and a lost reply produces a duplicate.
</details>

<details><summary>Hint 4: which statuses mean what</summary>

`200` and `202`: delivered. `409`: the receiver already has this delivery: success (exit 0, "already delivered"). `429` and `5xx`: retry with backoff. Other `4xx` (including `401`): your request is wrong; retrying cannot help; exit 3. Network errors (`requests.ConnectionError`, `requests.Timeout`): retry, and after the last attempt exit 2.
</details>

<details><summary>Hint 5: a stub receiver for the retry test</summary>

A twenty-line `http.server` handler that counts requests, answers `503` for the first two and `202` afterwards, and appends `self.headers["X-GitHub-Delivery"]` to a list is enough. After the script exits 0, print the list: it must contain one id three times.
</details>

<details><summary>Hint 6: running the lab receiver for the tests</summary>

`bash setup.sh` and `bash solution.sh` in the lab folder give you a working receiver in `~/c05-lab14`; start it with `WEBHOOK_SECRET=lab-webhook-secret .venv/bin/python receiver.py` (it listens on 8141 and posts to the sink on 8142). Reading your own receiver's code is fine; the point of this assignment is the sender.
</details>
