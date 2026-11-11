# C01-L12 Practical assignment: reference solution

Open only after you have a complete answer of your own. This solution was tested with Python 3 against the course copy of brewbase-mini v1; your log will show your own dates.

## 1-3. The new route in `brewbase_mini.py`

Add this branch to `do_GET`, directly after the existing `/orders` branch and before the final `else` (shown with the existing lines around it):

```python
        elif self.path == "/orders":
            self.respond(200, ORDERS)
        elif self.path.startswith("/orders/"):
            wanted = self.path[len("/orders/"):]  # the text after /orders/, for example "1"
            order = next((o for o in ORDERS if str(o["id"]) == wanted), None)
            if order:
                self.respond(200, order)
            else:
                self.respond(404, {"error": "no such order", "id": wanted})
        else:
            self.respond(404, {"error": "no such path", "path": self.path})
```

Why it works: `/orders` (exact) still matches the earlier branch first, so the list is unchanged. Comparing text with text (`str(o["id"]) == wanted`) means a non-numeric id such as `abc` simply matches nothing and gets the same 404 as a missing order, with no chance of a crash.

## 4. The client command in `brewbase_client.py`

Add this branch to `main()`, for example before the `health` branch:

```python
    elif args[0] == "order-status" and len(args) == 2:
        status, order = call("GET", f"/orders/{args[1]}")
        print(f"HTTP {status}  order #{order['id']}: {order['item']} ({order['status']})")
```

A 404 never reaches the `print`: `call()` prints the status and the error body and exits.

## 5. Test log (Ubuntu 24.04, terminal 2; server restarted after the edits)

```bash
python3 brewbase_client.py order 2
for p in 1 99 abc; do curl -s -w '  -> %{http_code}\n' http://127.0.0.1:8080/orders/$p; done
curl -s http://127.0.0.1:8080/orders; echo
python3 brewbase_client.py order-status 1
python3 brewbase_client.py order-status 99
```

```text
HTTP 201  order #1: Flat white (PENDING)
{"id": 1, "item": "Flat white", "status": "PENDING"}  -> 200
{"error": "no such order", "id": "99"}  -> 404
{"error": "no such order", "id": "abc"}  -> 404
[{"id": 1, "item": "Flat white", "status": "PENDING"}]
HTTP 200  order #1: Flat white (PENDING)
HTTP 404  {"error": "no such order", "id": "99"}
```

Also confirm the old endpoints: `curl -s http://127.0.0.1:8080/menu`, `/hours` and a `POST /orders` behave exactly as before.

## 6. After a restart (example answer)

> After a restart, `GET /orders/1` returns 404 even though order 1 existed a minute earlier. The orders live only in the `ORDERS` list in the server process's memory, and that memory is released when the process stops. To keep orders across restarts they must be stored outside the process, in a database (C01-L14, C01-L15).

## Marking notes

- Accept an `int()` conversion with `try/except ValueError` instead of the string comparison, as long as `abc` returns 404 (not 400 or 500). Returning 400 for a non-numeric id is defensible in general API design, but the requirement here says 404; deduct a little and mention it.
- A branch placed after the final `else`, or one that changes the exact `/orders` branch so the list stops working, fails criterion 3.
- Building the response with `self.send_response`/`wfile.write` directly instead of `respond()` works but does not follow the pattern; mention it in feedback.
- The restart explanation must mention that the data was in memory.
