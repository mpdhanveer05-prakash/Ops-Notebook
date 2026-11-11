# C01-L11 Practical assignment: reference solution

Open only after you have a complete answer of your own.

All requests were sent from a terminal in the Ubuntu VM to brewbase-mini started with `BREWBASE_HOST=127.0.0.1 python3 ~/c01-labs/_shared/brewbase-mini/v1/brewbase_mini.py`. Order ids depend on how many orders you created before.

**1-2. Observation table**

| # | Method | Path | Body sent | Status | What the response means |
|---|---|---|---|---|---|
| 1 | GET | `/healthz` | - | 200 | Process is up: `{"status": "ok"}` |
| 2 | GET | `/menu` | - | 200 | Array of 3 items, each with `id`, `name`, `price_cents` |
| 3 | GET | `/orders` | - | 200 | `[]` at first: an empty array, no orders yet |
| 4 | POST | `/orders` | `{"item_id": 2}` | 201 | Order created: `{"id": 1, "item": "Flat white", "status": "PENDING"}` |
| 5 | GET | `/orders` | - | 200 | Array now contains the order from row 4 |
| 6 | POST | `/orders` | `{"item_id": 9}` | 400 | No item 9 on the menu; body explains the expected format |
| 7 | POST | `/orders` | `hello` | 400 | Body is not JSON |
| 8 | POST | `/menu` | - | 405 | `/menu` is read-only; `Allow: GET` |
| 9 | GET | `/drinks` | - | 404 | `{"error": "no such path", "path": "/drinks"}` |
| 10 | DELETE | `/orders/1` | - | 501 | DELETE not implemented at all; HTML error page from Python's server framework, not JSON |

Commands for rows 4, 8 and 10, for example:

```bash
curl -i -X POST -H 'Content-Type: application/json' -d '{"item_id": 2}' http://127.0.0.1:8080/orders
curl -i -X POST http://127.0.0.1:8080/menu
curl -i -X DELETE http://127.0.0.1:8080/orders/1
```

**3. The contract (brewbase-mini v1, as observed)**

- `GET /healthz`: no body. Success 200 `{"status": "ok"}`.
- `GET /menu`: no body. Success 200, JSON array of items `{"id": int, "name": string, "price_cents": int}`. `POST /menu`: 405 with `Allow: GET`.
- `GET /orders`: no body. Success 200, JSON array of orders `{"id": int, "item": string, "status": string}`; empty array when there are none.
- `POST /orders`: expects JSON `{"item_id": <id from /menu>}`. Success 201 with the new order, status `PENDING`. Error 400 with `{"error": ...}` if the body is not JSON, lacks `item_id`, or names an unknown item.
- Any other path with GET or POST: 404 `{"error": "no such path", "path": ...}`. PUT, DELETE and other methods: 501 (HTML, not JSON).
- Observed limitation: orders disappear when the server restarts (you can show this by restarting it and calling `GET /orders`).

**4. JSON path and money**

`[1].name` = `"Flat white"`, `[1].price_cents` = `310`, which is **3.10** in the shop's currency (310 / 100). Other items are equally correct: `[0]` Espresso 220 = 2.20; `[2]` Chai latte 340 = 3.40.

**5. Recommendation (example)**

> Notifying the barista's screen should go through a queue. The customer only needs to know the order was accepted, so they should not wait for the barista screen to answer. If the barista screen is restarting or its network is briefly down, queued notifications wait and are delivered when it comes back, instead of orders failing. The cost is an extra component (the broker) to run and monitor, and the screen may show an order a second or two later than a direct call would. Because messages can be delivered twice after a retry, the screen should ignore an order id it has already shown.

**6. Token example**

```bash
# Ubuntu 24.04. BREWBASE_TOKEN is loaded from a protected file or secret store, never typed here.
curl -i -H "Authorization: Bearer $BREWBASE_TOKEN" http://127.0.0.1:8080/orders
```

**Marking notes**

- Accept any eight or more correct rows. Check particularly that the 501 row is explained as coming from the framework (HTML body) rather than the application.
- The contract must not invent endpoints (for example `GET /orders/1` returns 404 on brewbase-mini v1; a learner who lists it as working has not tested it).
- A synchronous recommendation is acceptable only if it is justified with trade-offs (for example "the barista must see it before we confirm") and acknowledges what happens when the screen is down.
- Any real-looking token value is an automatic fail for criterion 5.
