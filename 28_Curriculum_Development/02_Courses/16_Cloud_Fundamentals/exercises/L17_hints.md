# C16-L17 Securing a cloud workload: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: describing staging</summary>

Keep it small: a load balancer, one application tier, one database, two buckets (uploads and logs), a CI pipeline and an admin path. Write the settings as a short YAML or bullet list, the way the lab files do, so a reviewer can point at lines. The weaknesses must be visible in those settings, not only in your head.
</details>

<details>
<summary>Hint 2: choosing six weaknesses</summary>

Pick six from the ten in section 4.2, spread across layers (network, storage, identity, secrets, platform, detection). Vary the shape: for instance an `uploads` bucket that is public with a note "customers upload receipts", a debug flag that prints the environment, a staging database that accepts connections from the whole VPC range plus a vendor range. Subtle beats obvious.
</details>

<details>
<summary>Hint 3: severity and ranking</summary>

For each finding write one sentence of the form "an attacker could ..., and it is easy/hard because ...". Rank by the worst consequence first, then by how easy it is. Staging holding copies of production data counts as production for severity purposes.
</details>

<details>
<summary>Hint 4: the scripts</summary>

Create the data key in a temporary file in the current directory (`mktemp ./.dk.XXXXXX`) and remove it with `trap 'rm -f "$dk"' EXIT`, so it disappears even if a command fails. On Windows Git Bash, OpenSSL cannot read `/tmp/...` paths, which is why the temporary file stays in the current directory. Wrap the data key with `openssl enc ... -pass file:$master` and store it as `FILE.key.enc`.
</details>

<details>
<summary>Hint 5: the test</summary>

Generate a file (`seq 1 5000 > data.txt`), run `envelope.sh`, run `decrypt.sh` to a different name and compare `sha256sum` of both. Add `ls -A` after the run to show that no `.dk.*` file remains. Also try decrypting with the wrong master key file once, and note what error you get.
</details>

<details>
<summary>Hint 6: self-review checklist</summary>

- Six different weaknesses, each tied to a visible setting?
- Every fix is a concrete change?
- Scripts use `set -euo pipefail` and clean up the temporary key?
- No real-looking secrets, no private keys committed?
</details>
