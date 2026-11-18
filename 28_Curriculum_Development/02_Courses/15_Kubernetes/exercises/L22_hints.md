# C15-L22 NetworkPolicy and protecting Secrets: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: design before YAML</summary>

Draw the four flows as arrows: gateway to `web`, `web` to `orders-api`, `orders-api` to `postgres`, and every Pod to DNS. For each arrow you need an **egress** rule at the sender and an **ingress** rule at the receiver once both ends are isolated. Start with `default-deny-all` and the DNS rule.
</details>

<details>
<summary>Hint 2: selecting the gateway namespace</summary>

Use `namespaceSelector` with `matchLabels: {kubernetes.io/metadata.name: gateway-system}` and, in the same list item, a `podSelector` if you want to restrict to the gateway Pods. Create the namespace first so the label exists.
</details>

<details>
<summary>Hint 3: deny-test.sh</summary>

Use `kubectl run ... --rm -i --restart=Never --image=docker.io/curlimages/curl:8.10.1 --labels app=web -- curl -s -m 3 -o /dev/null -w '%{http_code}' URL`. Allowed path: expect `200`. Blocked path: expect `000`. Give the test Pods the same labels as the real client so your policies match them. Count mismatches and `exit` with the count.
</details>

<details>
<summary>Hint 4: the secrets comparison</summary>

For the yearly PostgreSQL password, Git-friendly encryption (Sealed Secrets or SOPS) is simple and enough. For the monthly-rotating API key that already lives in a company secret manager, ESO avoids copying it into Git and picks up rotations. Name one risk for each tool (key backup, key distribution, dependency on the external store).
</details>
