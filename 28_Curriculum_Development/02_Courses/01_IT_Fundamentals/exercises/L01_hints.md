# C01-L01 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: uncompressed size</summary>

Width × height × bytes per pixel. The answer is in bytes; divide by 1,000,000 for MB. The compression ratio is uncompressed size ÷ compressed size.
</details>

<details><summary>Hint 2: daily and yearly volume</summary>

People × photos per person per day × size per photo gives the daily volume. Multiply by 365 for a year. Keep everything in bytes until the end, then convert once.
</details>

<details><summary>Hint 3: GB vs GiB</summary>

Decimal GB: divide bytes by 1,000,000,000. Binary GiB: divide bytes by 1,073,741,824 (2³⁰). Your GiB number should be about 7% smaller.
</details>

<details><summary>Hint 4: will one disk be enough?</summary>

A "4 TB" disk holds 4 × 10¹² bytes. Divide by the daily volume to get the number of days. Compare with 365.
</details>

<details><summary>Hint 5: the manager summary</summary>

Lead with the decision (enough or not, for how long), then one number that supports it, then one risk or caveat (for example: a single disk is one point of failure; C24 covers backup design properly).
</details>
