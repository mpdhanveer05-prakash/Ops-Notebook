# C12-L16 The deploy host cannot pull: reference solution and marking notes

`labs/LAB16_Break_The_Machine_The_Deploy_Host_Cannot_Pull/solution.sh` applies this solution automatically. The lab has **not been run against a container engine** yet; the expected messages below are the documented behaviour of the tools.

## The four faults, in the order they appear

| # | Error text (shortened) | Step of the flow | Fix |
|---|---|---|---|
| 1 | `x509: certificate signed by unknown authority` | TLS handshake, before credentials | Copy `pki/ca.crt` to `trust/ca.crt`; set `DEPLOY_CERT_DIR=trust`. Never copy `ca.key`. |
| 2 | `unauthorized: authentication required` | Credential check | `skopeo login --authfile /work/auth.json --cert-dir /work/trust -u labuser --password-stdin registry:5000`; set `DEPLOY_AUTHFILE=auth.json` |
| 3 | `manifest unknown` for `brewbase/order-api` | Finding the manifest | The repository is `brewbase/orders-api`: fix the missing `s` |
| 4 | `no image found in image index for architecture ...` for tag `1.4.1` | Platform selection | Use the digest in `expected.digest` (`DEPLOY_REF=@sha256:...`) instead of the tag |

Final step: `DEPLOY_REGISTRY=cache:5000`. The cache is anonymous for reads and trusts the origin through `SSL_CERT_FILE`, so the pull succeeds and the cache stores the repository.

Final `deploy.env`:

```text
DEPLOY_REGISTRY=cache:5000
DEPLOY_REPO=brewbase/orders-api
DEPLOY_REF=@sha256:<value from expected.digest>
DEPLOY_CERT_DIR=trust
DEPLOY_AUTHFILE=auth.json
```

Faults 1 and 2 may appear in either order if a learner supplies the auth file first (the TLS error still comes first, because the handshake precedes any credential). Accept any order as long as each fix is justified by the message.

## Marking notes (20 points)

- 8 points, two per fault: the fix works and no insecure setting is used.
- 4 points: pulled by digest through the cache; `check.sh` passes.
- 5 points: the runbook states the exact error, the step and the fix for each fault, in the learner's own words.
- 3 points: the tagging policy (at most eight lines) names tags that move and tags that do not, and says production deploys a digest.

Common deductions: copying the CA **key**; using `skopeo --src-tls-verify=false` (fails the no-insecure criterion); fixing faults by editing `deploy.sh` instead of `deploy.env`; a runbook that only lists commands without error text.

## Model tagging policy

Every merge pushes `sha-<short commit>`; a Git tag `vX.Y.Z` pushes `X.Y.Z`, `X.Y` and `X`. `X.Y.Z` and `sha-*` never move, enforced by registry immutability; `X.Y` and `X` move to the newest patch; `latest` is for humans only. Production deploys `X.Y.Z@sha256:<digest>`, with the digest recorded from the push output. Retention keeps all releases, the last 30 days of SHA tags, and anything deployed.
