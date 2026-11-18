# C11-L05 Test automation strategy in pipelines: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the quantity 21 test</summary>

Copy the style of the existing tests in `tests/api/integration.test.js`: `POST /orders` with `{ item: "latte", quantity: 21 }`, assert status 400, then `GET /orders` and assert that no returned order has `quantity === 21`. Do not assert on the total number of orders; other tests create orders too.
</details>

<details>
<summary>Hint 2: extending the contract</summary>

Add a third interaction to `contracts/web-orders.json` with `request.method` `GET` and a path. The verifier does not know order ids in advance, so first create one (the first interaction already does) or change the verifier to remember the id from the create interaction. A `fields` response spec checks `id`, `item`, `quantity` and `status` types. Break the provider by changing `quantity` to a string in `src/store.js`, run the verifier, then revert.
</details>

<details>
<summary>Hint 3: comparing the two failures</summary>

Look at the failing step's name and time in each run's log. With `drop_readiness` the very first step (`docker compose up --wait`) fails and prints which container is unhealthy; with a failing test the job fails after building, starting and waiting, minutes later. Note both durations.
</details>

<details>
<summary>Hint 4: the trace</summary>

Change the expected text in `e2e/order.spec.js` to `"SHIPPED"` and push. Download `playwright-traces`, unzip, and run `npx playwright show-trace <path>/trace.zip`. Describe the failing `expect` action and the network request to `/api/orders/<id>` that shows status `CONFIRMED`.
</details>

<details>
<summary>Hint 5: a quarantine that still runs</summary>

Tag the test in its title (for example `@quarantine`), exclude it from the required job with `--grep-invert @quarantine`, and add a separate job (not part of `ci-success` or any required check) that runs only `--grep @quarantine`. Record owner and expiry date in the notes file.
</details>
