# C01-L11 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: where to start</summary>

Start with the paths the lesson already mentions: `/healthz`, `/menu` and `/orders`. Send a GET to each with `curl -i`. Then try a path that probably does not exist, such as `/drinks`. Record every request immediately, before you forget what you typed.
</details>

<details><summary>Hint 2: finding a 201, a 400 and a 405</summary>

- 201: create something. Which path accepts new things? Which method creates? What body format did section 7 use?
- 400: send that same request with a body that is not valid JSON, or with an `item_id` that is not on the menu.
- 405: send a method that creates things to a path that should only be read.
</details>

<details><summary>Hint 3: finding a 501</summary>

Try methods that brewbase-mini might not implement at all: `-X PUT` or `-X DELETE`, on any path. Compare the `Content-Type` of this answer with the others: who produced it?
</details>

<details><summary>Hint 4: writing the contract</summary>

Group your table rows by method and path. For each endpoint write three lines: *expects* (body or nothing), *returns on success* (status and the shape of the JSON), *errors* (status and when). Only list what you observed.
</details>

<details><summary>Hint 5: the money conversion</summary>

`price_cents` is in hundredths of the currency unit. Divide by 100: 310 cents is 3.10. Write the path with the index of the item in the top-level array, for example `[1].name`.
</details>

<details><summary>Hint 6: sync or queue?</summary>

Ask: does the customer need the barista's screen to have updated before they see "Order received"? What should happen to new orders if the barista screen is restarting? Use two rows of the comparison table in section 4.9.
</details>
