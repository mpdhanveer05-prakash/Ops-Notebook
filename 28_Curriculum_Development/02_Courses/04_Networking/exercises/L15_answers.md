# L15 Knowledge Check — Answers

## C04-L15 · TLS, certificates and HTTPS

---

**Q1. Correct answer: b) The server's certificate and a signature made with the corresponding private key**

In TLS 1.3, the server authenticates itself by sending its certificate (containing its public key) and a `CertificateVerify` message: a digital signature over the handshake transcript, computed with the server's private key. The client verifies the signature using the public key in the certificate, and verifies the certificate chain up to a trusted root CA. This proves the server possesses the private key corresponding to the public key in the certificate.

---

**Q2. Correct answer: b) The list of DNS names and IP addresses the certificate is valid for**

The Subject Alternative Name (SAN) extension lists the hostnames (`DNS:` entries) and IP addresses (`IP:` entries) that the certificate covers. Modern TLS clients (browsers, curl, OpenSSL) validate the hostname the client connects to against the SANs only; the `commonName` field is ignored for hostname validation. A certificate for `shop.brewbase.test` must have `DNS:shop.brewbase.test` in its SANs.

---

**Q3. Correct answer: b) Only the leaf certificate was presented; no intermediate was sent**

In `openssl s_client` output, `depth` indicates the position in the certificate chain: `depth=0` is the leaf (end-entity) certificate, `depth=1` is the first intermediate CA, `depth=2` is the root CA (or second intermediate). Seeing only `depth=0` means the server sent only the leaf certificate without its signing intermediate, which will cause verification failures on clients that do not have the intermediate cached.

---

**Q4. Correct answer: b) They reduce the window in which a compromised private key can be misused**

If a private key is stolen or a certificate is mis-issued, a short lifetime limits how long the attacker can impersonate the server. With a 90-day certificate, the worst case is 90 days of exposure; with a 2-year certificate it is 2 years. Short lifetimes also force automation: they are too short to manage manually, so operators must use ACME clients, which eliminates the human error that causes forgotten-renewal incidents.

---

**Q5. Correct answer: c) The application protocol (e.g. `http/1.1` vs `h2`)**

ALPN (Application-Layer Protocol Negotiation) is a TLS extension that lets the client list its supported application protocols (e.g. `h2`, `http/1.1`) in the `ClientHello`. The server picks one and announces it in the `ServerHello`. This allows HTTP/2 (`h2`) to be negotiated inside TLS without an extra round trip, so the first request can be HTTP/2 without a protocol-upgrade exchange. ALPN identifiers are registered with IANA.

---

**Q6. Correct answer: c) That the browser must use HTTPS for all future requests to this origin for the specified duration**

The `Strict-Transport-Security` header (HSTS) instructs the browser to send all requests to the origin over HTTPS for `max-age` seconds, regardless of what scheme is in a URL the user clicks or types. Even if the user navigates to `http://shop.brewbase.test`, the browser upgrades it to HTTPS internally before making the request. This prevents SSL-stripping attacks. `includeSubDomains` extends the policy to all subdomains.

---

**Q7. Correct answer: c) `unable to get local issuer certificate`**

When NGINX serves only the leaf certificate, the client must build the chain from the leaf to a trusted root on its own. If the intermediate CA's certificate is not cached locally, the client cannot find the issuer of the leaf and reports `unable to get local issuer certificate` (OpenSSL error 20). The fix is to serve a full chain: concatenate the leaf certificate followed by the intermediate certificate(s) and set that file as `ssl_certificate` in NGINX.

---

**Q8. Correct answer: b) `openssl x509 -noout -enddate -in cert.pem`**

`openssl x509 -noout -enddate -in cert.pem` reads the certificate file and prints the `notAfter` date without connecting to any server. The output looks like `notAfter=Jan  1 00:00:00 2026 GMT`. This command is suitable for use in monitoring scripts and cron jobs. Option (a) connects to a live server; option (c) verifies the chain but does not print expiry; option (d) makes an HTTP HEAD request but does not inspect the certificate directly.
