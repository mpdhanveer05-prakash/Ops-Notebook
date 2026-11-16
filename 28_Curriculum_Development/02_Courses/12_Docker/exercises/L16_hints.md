# C12-L16 The deploy host cannot pull: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: reading the first error</summary>

Run `bash ~/c12-lab16/deploy.sh` and read the **last** line of the output. Which of the four messages in section 5.2 is it? Messages that occur earlier in the flow hide the later ones, so fix in the order of the flow: TLS first, then credentials, then names, then platform.
</details>

<details>
<summary>Hint 2: the first fault is not the one that looks like "login"</summary>

Before the registry ever asks for a credential, the deploy host must trust its certificate. An `x509` error comes first. The deploy host reads CA certificates from the folder named by `DEPLOY_CERT_DIR` (inside the lab folder). A `ca.crt` file in that folder is enough. Copy only the certificate.
</details>

<details>
<summary>Hint 3: saving a credential</summary>

`skopeo login --authfile FILE -u USER --password-stdin HOST:PORT` writes an auth file. Run it in the same kind of container as the deploy host (same network, the lab folder mounted at `/work`, `--cert-dir /work/trust` so that the login itself trusts the CA). Pipe the password in with `printf` so it does not appear in your shell history. Then set `DEPLOY_AUTHFILE` to the file name.
</details>

<details>
<summary>Hint 4: manifest unknown</summary>

The registry is happy with your certificate and credential and says it has no such manifest. List what it has: `curl --cacert ~/c12-lab16/pki/ca.crt -u USER:PASSWORD https://localhost:5443/v2/_catalog` and then `/v2/<repository>/tags/list`. Compare every character of your repository name with the list.
</details>

<details>
<summary>Hint 5: "no image found in image index for architecture"</summary>

The tag `1.4.1` points to an index that lists only the other CPU architecture. You do not need to fix the registry; stop deploying by that tag. The assignment wants the digest recorded in `expected.digest`, written as `@sha256:...` in `DEPLOY_REF`.
</details>

<details>
<summary>Hint 6: the cache</summary>

Change `DEPLOY_REGISTRY` to `cache:5000`. The cache has its own copy of the certificate, signed by the same CA, so the same trust folder works. The cache authenticates to the origin for you; the deploy host needs no credentials to read from it, but leaving the auth file in place is harmless.
</details>

<details>
<summary>Hint 7: the runbook</summary>

For each fault write three short parts: the error text, the step of the flow, the fix. Then at most eight lines of tagging policy. Someone who has never seen the lab should be able to repeat your fix in under ten minutes.
</details>
