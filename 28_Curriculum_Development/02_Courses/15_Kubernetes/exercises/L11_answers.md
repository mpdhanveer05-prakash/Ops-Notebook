# C15-L11 Gateway API - getting traffic into the cluster: knowledge check answers

1. **(b).** The Ingress API is GA and frozen: still served, no new features. ingress-nginx, one implementation, is retired; Ingress is not removed and other controllers keep supporting it.

2. GatewayClass: infrastructure provider (which controller implements Gateways). Gateway: cluster operator (listeners, ports, TLS, who may attach). HTTPRoute (or another Route kind): application team (which requests go to which Services).

3. The route does not attach, because `Same` only allows routes from the Gateway's own namespace (`infra`). The HTTPRoute's `status.parents[].conditions` shows `Accepted: False` with reason `NotAllowedByListeners`. Fix by changing `allowedRoutes` (for example a label selector) and labelling the namespace.

4. Weights are relative: 3/(3+1) = 75% and 25%. Of 400 requests, 100 expected for the second backend; standard deviation sqrt(400 x 0.25 x 0.75) = about 8.7, so roughly 80-120 is normal.

5. A **ReferenceGrant**, in the **backend's** namespace, by whoever owns that namespace's Services (the target's owner). `from` names the HTTPRoute kind and the route's namespace, `to` names kind Service.

6. `Terminate`: the Gateway decrypts TLS and forwards plain HTTP, so it can read host, path and headers (HTTPRoute, GRPCRoute). `Passthrough`: the encrypted stream is forwarded untouched and the Gateway can route only by SNI (TLSRoute).

7. Two OR-ed matches. Match 1 (AND): path starts with `/api` **and** header `x-a: 1`. Match 2: path exactly `/health`. So `GET /api/x` with `x-a: 1` and `GET /health` match; `GET /api/x` without the header does not; `GET /health/` does not (Exact).

8. It creates a private key and a signing request, gets it signed by the issuer, and writes a Secret (`tls.crt`, `tls.key`, `ca.crt`) named in `spec.secretName`. The Gateway listener references that Secret in `certificateRefs`.

9. `kubectl get ingressclass`; `kubectl get pods -A -l app.kubernetes.io/name=ingress-nginx`; `kubectl get ingress -A -o yaml | grep -c 'nginx.ingress.kubernetes.io'` (or count annotation keys with `jq`).

10. The tool translates what has a Gateway API equivalent and warns about the rest (snippets, custom annotations), and generated names, class names and hostnames need review. Behaviour must be tested side by side; some features have no equivalent and need a design decision.

11. `--resolve` pins the name to an address without editing system files, and keeps the correct `Host` and TLS name, so certificate checks stay meaningful. `--cacert` proves the certificate chain; `-k` disables all verification and would hide a real certificate fault.
