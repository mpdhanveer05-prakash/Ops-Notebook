# C12-L17 Shrink the Brewbase images and prove it: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: start with the baseline numbers</summary>

Run `bash ~/c12-lab17/measure.sh baseline node:22` before you write any other Dockerfile. If you skip this, you have no "before". Look at the CSV row it appended: the size is in bytes.
</details>

<details>
<summary>Hint 2: what the three Dockerfiles should look like</summary>

Each is five or six lines: `FROM <base>`, `WORKDIR /app`, `COPY package.json server.js ./`, a non-root `USER` (for `slim` and `alpine` the user is called `node`; for distroless the `:nonroot` tag already selects it), `EXPOSE 3000`, and `CMD`. Only the `FROM` line (and the `CMD` form for distroless) should differ between them, so that the comparison is fair.
</details>

<details>
<summary>Hint 3: the distroless CMD</summary>

The distroless Node image's entrypoint is the Node binary. `CMD ["node", "server.js"]` would run `node node server.js` and fail. Use `CMD ["server.js"]`.
</details>

<details>
<summary>Hint 4: the second argument of measure.sh</summary>

It is the base image whose cold pull is timed: `node:22-slim`, `node:22-alpine`, and the distroless image with the tag you used in the Dockerfile.
</details>

<details>
<summary>Hint 5: the recommendation</summary>

Do not simply pick the smallest. Write one paragraph that says what you recommend for orders-api, then give the evidence from your table, then one sentence on what you gave up. Mention how an engineer would debug a failing container of the image you recommend. Name the alternative you rejected and the single fact that rejected it.
</details>

<details>
<summary>Hint 6: the 50 percent check keeps failing</summary>

Compute the reduction yourself: (baseline size - variant size) / baseline size. If the best variant is below 50 percent, run `docker history` on it: a large row that is not the base usually means too much was copied. Also check that you copied named files, not `.`.
</details>
