# C16-L13 Block, file and object storage: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the S3 calls you need</summary>

Buckets: `create-bucket` (with `LocationConstraint` for non-default regions). Versioning: `put-bucket-versioning` with `Status=Enabled`. Lifecycle: `put-bucket-lifecycle-configuration`. Objects: `put-object`, `list-object-versions`, `copy-object`, `delete-object`. Links: `aws s3 presign` or boto3 `generate_presigned_url`. Keep one shell variable for the endpoint so you cannot hit a real provider by accident.
</details>

<details>
<summary>Hint 2: two kinds of lifecycle rule</summary>

`Expiration` with `Days` acts on the **current** version (in a versioned bucket it adds a delete marker). `NoncurrentVersionExpiration` with `NoncurrentDays` acts on **old** versions. A rule needs a `Filter`; use an empty `Prefix` to match everything, or `app/` to match one prefix. Put both kinds in one call; the call replaces the whole configuration of the bucket.
</details>

<details>
<summary>Hint 3: restoring a deleted object</summary>

In a versioned bucket, `delete-object` without a version ID adds a **delete marker**. `list-object-versions` shows it under `DeleteMarkers` with `IsLatest: true`. Delete **that marker's version ID** (`delete-object --version-id MARKER_ID`) and the previous version becomes current again. Restoring an overwritten object is different: copy the old version over the key.
</details>

<details>
<summary>Hint 4: the presigned URL tests</summary>

Create the URL with `--expires-in 5`, fetch it at once with `curl -s -o /dev/null -w '%{http_code}\n' "$URL"` (expect 200), `sleep 6`, fetch again (expect 403). For the 300-second URL, explain the leak risk: anyone who has it can read the object for five minutes, from anywhere, with no login, and it may appear in logs, browser history and referrer headers.
</details>

<details>
<summary>Hint 5: the cost table</summary>

For each data type write size, unit price, request and retrieval estimate, and egress estimate. Use a month of 730 hours only for time-based items; storage is GB-month. Check the arithmetic twice and cite the pricing page and date. State what each protection does not cover (for example, versioning does not help if the whole bucket or account is deleted).
</details>
