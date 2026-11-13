# C05-L14 Knowledge check: answers

1. Advantages: events arrive within seconds instead of up to 30 s later (15 s on average); far fewer requests (one per event instead of `86400 / 30 = 2880` a day, mostly empty); no credentials or client loop on the consumer's side for the trigger itself. Disadvantages: the consumer must run a publicly reachable (or tunnelled) HTTP server that needs authentication of senders; deliveries can be lost or duplicated, so you need dedupe, idempotent processing and sometimes a reconciliation poll; debugging is harder because the sender controls timing. (Any two of each, sensibly argued.)

2. GitHub signs the exact bytes it sent. `json.loads` followed by `json.dumps` produces different bytes (different spacing, key order, escaping), so the HMAC of the re-serialised text never equals the sender's. The developer's tests pass only because they sign the same `json.dumps` output on both sides, which proves nothing about real traffic. Fix: verify over the raw request body (`request.get_data()` in Flask, `await request.body()` in FastAPI), and parse the JSON only after the signature is verified.

3. (b). `compare_digest` takes the same time wherever the two values differ, so an attacker cannot measure how many leading characters of a guessed signature were correct. (a), (c) and (d) are false.

4. `sha256=757107ea0eb2509fc211221cce984b8a37570b6d7586c22c46f4379c8b043e17` (verified with Python's `hmac` and with `printf 'Hello, World!' | openssl dgst -sha256 -hmac "It's a Secret to Everybody"`, and equal to the example in GitHub's documentation). GitHub sends it in the `X-Hub-Signature-256` header, with the prefix `sha256=` before the 64 hexadecimal characters.

5. Defences: (a) remember delivery ids and reject a repeat with `409` (relies on the id being unique per delivery and on the receiver keeping the ids, ideally in persistent storage with an expiry long enough to cover the replay window); (b) a timestamp that is part of the signed string, with the receiver rejecting requests older than a few minutes (relies on both clocks being roughly right and on the timestamp being signed). An unsigned timestamp header is not a defence because an attacker can replace it with the current time without invalidating the signature; only a timestamp covered by the HMAC cannot be changed.

6. The sender gives up at 10 s and retries, so the receiver gets the same event again while the first run is still going: duplicate work, duplicate chat messages, possibly two deployments, and a sender that may eventually disable the webhook. Redesign: (1) verify the signature on the raw bytes; (2) check and record the delivery id atomically (return `409` for a repeat); (3) put the event on a queue; (4) return `202` immediately. A worker does the 14-second job from the queue, and processing is idempotent in case of redelivery.

7. (a) `202`; (b) `409`; (c) `401`; (d) `200` (the lab's receiver answers `pong`); (e) `202` with `ignored`: returning an error for event types you do not handle can make some senders disable the webhook.

8. For example:

   ```bash
   SIG=$(openssl dgst -sha256 -hmac "$WEBHOOK_SECRET" push.json | sed 's/^.* //')
   curl -s -w ' -> %{http_code}\n' -X POST http://127.0.0.1:8141/webhook \
        -H "Content-Type: application/json" -H "X-GitHub-Event: push" -H "X-GitHub-Delivery: t-1" \
        -H "X-Hub-Signature-256: sha256=$SIG" --data-binary @push.json
   ```

   `--data-binary` sends the file's exact bytes. `-d @file` strips carriage returns and newlines, so the body would differ from the bytes that `openssl` signed and the signature would not match.

9. Must not: the webhook URL or any token, the HMAC secret or signature, raw payloads or headers that may contain credentials or personal data, stack traces with file paths and credentials. Should: the state first (`[FAILED]`), what was deployed (service and version), where (environment), who or what triggered it, and a link to the run or runbook.

10. Delivery is at least once: the sender retries when it sees no timely `2xx` (even if you did process the event but your answer was lost or slow), and operators can redeliver manually from the provider's UI. Techniques: deduplicate on the delivery id (after authentication, atomically) and make the action itself idempotent (keyed by the event's own identity, such as the commit sha, with upsert or `ON CONFLICT DO NOTHING`).
