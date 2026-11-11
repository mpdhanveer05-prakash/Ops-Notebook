# C01-L12 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: which method and which branch?</summary>

`GET /orders/1` is a GET request, so the new code goes in `do_GET`. The existing branch `elif self.path == "/orders":` only matches the path exactly, so `/orders/1` currently falls through to the final `else` (404). You need one more `elif`, before the `else`, that matches every path *starting with* `/orders/`. Python strings have a method for exactly that: `self.path.startswith("/orders/")`.
</details>

<details><summary>Hint 2: getting the id out of the path</summary>

Everything after `/orders/` is the id the client asked for. Slicing does it: `self.path[len("/orders/"):]` gives `"1"` for `/orders/1` and `"abc"` for `/orders/abc`. It is text, not a number. You can either compare it with the text form of each order id (`str(order["id"])`), which makes "abc" simply "not found", or convert it with `int(...)` and catch the `ValueError` for non-numbers.
</details>

<details><summary>Hint 3: finding the order</summary>

The `do_POST` method already finds a menu item with `next(i for i in MENU if i["id"] == item_id)`. The same idea works for orders. Give `next()` a second argument, `None`, so that it returns `None` instead of raising an error when nothing matches: `next((o for o in ORDERS if ...), None)`. Then: if you found one, `self.respond(200, order)`; otherwise `self.respond(404, {"error": ...})`.
</details>

<details><summary>Hint 4: the client command</summary>

Copy the `orders` branch in `main()` of `brewbase_client.py`. The new branch checks `args[0] == "order-status" and len(args) == 2`, calls `call("GET", f"/orders/{args[1]}")`, and prints the status and the order the same way the `order` branch does. You do not need any special 404 handling: `call()` already prints `HTTP 404 {...}` and exits without a traceback when the server answers with an error.
</details>

<details><summary>Hint 5: the test log and the restart question</summary>

Restart the server after each edit, create one order first (the list starts empty), then test four cases: `/orders/1`, `/orders/99`, `/orders/abc` and `/orders`. `curl -s -w ' -> %{http_code}\n' URL` prints the body and the status code on one line, which makes a tidy log. For the restart question, think about where `ORDERS` lives (section 4.6).
</details>
