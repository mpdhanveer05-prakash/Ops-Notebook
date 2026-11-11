# C01-L11 Knowledge check: answers

1. **c) The request reached a server, which reports that the service cannot handle requests right now.** Any status code proves an HTTP server received the request, so (b) is wrong. 503 is a 5xx code: the problem is on the server side (overload, start-up, maintenance or an unavailable dependency such as its database), so (a) is wrong. A missing or invalid token gives 401, not 503, so (d) is wrong. Retrying later may succeed; meanwhile the service owner should look at it.

2. **b) `-i` and `-d`.** `-i` includes the status line and headers in the output; `-d` sends a request body. `-I` (capital) sends a HEAD request and shows only headers, so it cannot send a body. `-H` adds a request header, which you would also normally use (`-H 'Content-Type: application/json'`), but it does not by itself send a body or show response headers.

3. **An API is a contract because clients are written against its published promises, not against its code.** The provider promises which requests it accepts and what it returns; clients rely on exactly that. As long as the promise holds, either side can change its internals.
   - *Breaking change (examples):* renaming `item_id` to `product_id` in `POST /orders`; changing `/menu` to `/drinks`; returning `200` instead of `201` if clients test for 201; changing `price_cents` from a number to a string such as `"3.10"`.
   - *Non-breaking change (examples):* adding a new optional field such as `"size": "large"` to menu items (clients that don't know it ignore it); adding a new endpoint such as `GET /hours`; making the server faster.

4. **Paths and values:**
   - (a) `address.postcode` = `"NB1 4QT"`
   - (b) `hours[0].opens` = `"07:00"` (index 0 is the first array element, the Mon-Fri entry)
   - (c) `features[0]` = `"wifi"`
   - Types: `seats` is a **number** (24, no quotes); `manager` is **null** (the key exists but has no value); `hours` is an **array** (of two objects).

5. **Command (Ubuntu, bash):**
   ```bash
   curl -i -X POST -H 'Content-Type: application/json' -d '{"item_id": 3}' http://127.0.0.1:8080/orders
   ```
   Expected status: **201 Created**, with a body like `{"id": 3, "item": "Chai latte", "status": "PENDING"}` (the id depends on how many orders were already created since the server started). `-i` shows the status line and headers; single quotes protect the JSON from the shell. `-X POST` is optional because `-d` already implies POST, but it makes the intent clear.

6. **405 comes from the application; 501 comes from the server framework.** brewbase-mini's own code knows the path `/menu` and has decided it is read-only, so it answers 405 and lists the allowed method in `Allow: GET`. DELETE, on the other hand, is not implemented anywhere in brewbase-mini (there is no handler for that method at all), so Python's `http.server` framework answers 501 Not Implemented before the application is even consulted. Both are refusals; 405 means "not this method *here*", 501 means "this server does not support that method at all".

7. **Use the queue.** Reasons (any two):
   - The customer should not wait 2-4 extra seconds for an e-mail before seeing "Order received".
   - When the e-mail provider is down, a synchronous design would either fail the order (bad: the order itself was fine) or need complicated error handling; with a queue, messages wait until the provider recovers.
   - At busy times, orders keep being accepted quickly while the worker sends e-mails at its own pace.

   *New problem introduced (any one):* the order response cannot say the e-mail was sent (only that it will be); a broker and a worker must be run and monitored; a message might be processed twice after a retry, so the worker must avoid sending duplicate receipts (idempotency); a growing queue must be noticed and alerted on.

8. **Polling** means your system repeatedly asks the other system "has anything happened?"; most answers are "no", and you learn about events only at your next poll. **A webhook** means the other system sends an HTTP request (usually POST) to a URL you registered as soon as the event happens. A webhook receiver should answer quickly (with a 2xx) because the sender may treat a slow answer as a failure and retry, producing duplicates, and because keeping connections open while doing slow work limits how many events you can receive; slow processing should be handed to a queue.

9. **Treat the token as compromised.** In order:
   1. Revoke (disable) the token immediately in the provider's console, or ask its owner to; then issue a new one and store it in a secret store or protected environment variable, not in chat.
   2. Delete or hide the chat message, knowing that this alone is not enough (others may already have copied it).
   3. Check what the old token could access and review the provider's access logs for use since the leak; raise an incident if it was used.
   4. Remind the team to share commands with placeholders, for example `-H "Authorization: Bearer $API_TOKEN"`, and then continue debugging with the new token loaded from a variable.
