# C12-L16 Registries, tagging strategy and pull limits: knowledge check answers

1. **b) `brewbase/orders-api`.** `ghcr.io` is the registry, `1.4.0` the tag. The repository is the path inside the registry; `ghcr.io/brewbase` is a registry plus a namespace, not the whole repository name.

2. **b) the digest.** When a reference has both a tag and a digest, Docker resolves the digest and ignores the tag. The tag is kept as a human-readable hint. Docker does not compare the two, so (c) is wrong, and there is no "newer" rule.

3. A tag is a pointer held by the registry, and anyone with push rights can repoint it, so the same name can return different content on different days. A digest is the SHA-256 hash of the manifest's bytes. The manifest lists the config and layer digests, so a change to any layer changes the manifest and therefore the digest. A different content cannot have the same digest, and the client recomputes the hash of what it received and rejects a mismatch. Credit also noting that a digest is not human-friendly, which is why tags are kept alongside.

4. Reasons: (1) `insecure-registries` turns off certificate verification for that registry, so anyone able to intercept the connection can impersonate the registry and serve altered images; (2) it hides the real problem and spreads: the cure for an untrusted issuer is trust, and the setting must then be copied to every host and other tools (such as skopeo or Kubernetes nodes) have their own settings. Correct fix: obtain the CA certificate of the private CA through a trusted channel and install it for that registry, for Docker as `/etc/docker/certs.d/registry.corp.example:5000/ca.crt` (no restart needed), or in the host trust store when many tools need it; also check that the registry certificate carries a SAN for the name used.

5. The tag the deployment asks for does not exist: `1.4.01` is a typo for `1.4.0` or `1.4.1`. `manifest unknown` is only returned after the TLS handshake succeeded and the credential was accepted (or the repository allows anonymous reads), so the earlier steps are fine; this narrows the problem to the name. Fix: copy the reference from the pipeline output, and add a step to the deployment pipeline that verifies the reference exists before rollout.

6. In order of effort: (a) authenticate every pull from the runners with a service-account token: lifts the limit from per-address anonymous to a per-account allowance (smallest change); (b) run a pull-through cache on the build network and point the daemons at it with `registry-mirrors` (only for Docker Hub images): repeated base-image pulls hit the cache and cost the quota only once; (c) copy the few base images the team uses into the company registry and reference them there: removes the dependency on the public service for builds entirely, and allows pinning by digest. Credit for noting the numbers must be checked on Docker's current page.

7. Tags for commit `3f9c2ab` tagged `v1.4.0`: `sha-3f9c2ab`, `1.4.0`, `1.4`, `1`. (`latest` may also be pushed for humans.) Movable: `1.4`, `1` and `latest`. Fixed: `sha-3f9c2ab` and `1.4.0` (enforce by registry immutability). Production should reference `1.4.0@sha256:<digest>` (the digest does the work, the tag is for people); a defensible alternative is the SHA tag if the digest is recorded elsewhere. Not acceptable: `latest` or `1`.

8. Base64 is a reversible encoding with no key: `echo <value> | base64 -d` recovers `user:password`, and anyone who can read the file can do that. Ways to avoid a long-lived secret there: a credential helper (`credsStore`/`credHelpers`) that keeps the secret in the OS secret store; a short-lived token in a temporary `DOCKER_CONFIG` directory deleted after a CI job; a token with read-only scope and expiry that is cheap to revoke.

9. Fetch the manifest and read the header, then pull:
   ```bash
   curl -sI --cacert ca.crt -u labuser:PASSWORD \
     -H 'Accept: application/vnd.oci.image.manifest.v1+json,application/vnd.docker.distribution.manifest.v2+json' \
     https://localhost:5443/v2/brewbase/orders-api/manifests/1.4.0 | grep -i docker-content-digest
   docker pull localhost:5443/brewbase/orders-api@sha256:<digest from the header>
   ```
   The `Accept` header matters: without it a registry may answer with a different manifest format and therefore a different digest. For a multi-platform tag the header shows the index digest. Accept any equivalent that uses the `Docker-Content-Digest` header or `docker buildx imagetools inspect`.
