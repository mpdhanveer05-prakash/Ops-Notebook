---
id: C04-L15
course: C04
module: C04-M5
title: TLS, certificates and HTTPS
level: intermediate
type: mixed
estimated_minutes: 180
prerequisites: [C04-L14]
environment: local-containers
cost: "Free"
tools: ["ubu1 (Ubuntu Server 24.04 VM)", "OpenSSL 3 command line (openssl)", "curl", "Docker Engine with the nginx:stable-alpine image", "tcpdump", "Wireshark on your host computer"]
diagrams: [C04-D16, C04-D17]
labs: [C04-LAB15]
browser: {runtime: linux, mode: practice}
deprecations: [DEP-73]
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# TLS, certificates and HTTPS

## 1. Lesson introduction

It is 07:40 on a Saturday. The first Brewbase shops open at 08:00, and the support channel lights up: customers ordering ahead on `shop.brewbase.test` see a full-page browser warning, "Your connection is not private". Some tap "Advanced" and carry on; most give up and buy coffee somewhere else. Nothing was deployed overnight. The servers are up, the network is fine, `ping` works and the application logs show no errors.

The cause is a date. The certificate that proves the website really is Brewbase expired at midnight. The renewal job had been failing quietly for weeks, and the reminder e-mails that used to arrive from the certificate authority no longer exist.

This lesson is about the layer that sits between TCP and HTTP and makes the padlock appear: **TLS (Transport Layer Security)**. You will learn:

- what TLS actually promises, and what it does not;
- how a handful of cryptographic building blocks (symmetric ciphers, key exchange, signatures, hashes) fit together in the TLS 1.3 handshake;
- what is inside a certificate and why a browser trusts one certificate but rejects another;
- how to create your own small certificate authority with `openssl`, issue a certificate for a lab site and serve it from NGINX;
- how to read the error messages of `curl` and `openssl s_client` and map each one to a cause: expired, untrusted, incomplete chain, wrong name;
- how certificate lifetimes are changing (they are getting much shorter) and why that makes automation and monitoring non-negotiable.

**The problem this lesson solves:** TLS errors are among the most common production incidents, and they are confusing because everything "below" them (DNS, routing, TCP) looks healthy. An engineer who can open a connection with `openssl s_client`, read the certificate chain and say "the intermediate is missing" in two minutes saves an outage. One who can't ends up restarting things at random.

## 2. Prerequisites

- **C04-L14 HTTP from request line to HTTP/3:** request and response structure, status codes, `curl -v`, HTTP/2 and the idea that HTTP/3 runs over QUIC.
- **C04-L12 DNS** (names resolve to addresses) and **C04-L11 TCP** (the three-way handshake, ports).
- Your lab VM `ubu1` (Ubuntu Server 24.04) from C04-L02, with internet access for `apt`.
- For the lab: Docker Engine on `ubu1`. If you do not have it yet, `sudo apt-get install -y docker.io` installs Ubuntu's packaged version, which is enough here. Course C12 (lesson C12-L01) installs Docker Engine properly from Docker's own repository and explains what it is; for this lesson you only need to run one NGINX container.
- Wireshark on your host computer (Windows, macOS or Linux desktop) for the last part of the lab. It is free from wireshark.org.

**Self-check (answer in your head before you start):**
1. When you type `https://` in a browser, which TCP port does it connect to by default?
2. If someone can read every packet between you and a web server, what could they learn from a plain `http://` login form?
3. Your browser shows a padlock. Who decided that the site is "really" who it says it is?

You should be able to answer the third question precisely by the end of section 4.6.

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** how symmetric encryption, public-key cryptography and certificates combine in a TLS 1.3 handshake.
2. **Create** a local certificate authority with `openssl`, **issue** a server certificate with subject alternative names (SANs) and **serve** HTTPS with NGINX.
3. **Inspect** certificate chains, SNI and ALPN with `openssl s_client` and `curl`.
4. **Diagnose** expired, untrusted, incomplete-chain and name-mismatch certificate errors.

## 4. Conceptual explanation

### 4.1 Three promises, and what TLS does not promise

Without TLS, HTTP travels as readable text. Anyone on the path (a shared Wi-Fi network, a compromised router, an ISP, a misconfigured mirror port) can read it and, worse, change it. TLS makes three promises about the bytes that travel between a client and a server:

| Promise | Meaning | What breaks without it |
|---|---|---|
| **Confidentiality** | Only the two ends can read the data | Passwords, session cookies and card numbers can be read by anyone on the path |
| **Integrity** | Any change to the data in transit is detected | An attacker can inject a script into a page or change an account number in a payment |
| **Authenticity** | The client knows it is talking to the real server (and optionally the server knows the client) | An attacker can pretend to be the bank; encryption alone would then only protect the conversation with the attacker |

The third promise is the one beginners underrate. Encryption with an unknown party is worthless: if you encrypt your password perfectly but send it to an impostor, you have lost it. Most of the complexity in TLS (certificates, authorities, chains) exists to deliver authenticity.

TLS does **not** promise everything:

- It does not hide **who** you talk to at the IP level. The server's IP address and port are visible in every packet, and (unless a newer feature called Encrypted Client Hello is used) the server name you ask for is visible in the first handshake message.
- It does not hide **how much** you send or **when**. Packet sizes and timing remain visible.
- It does not protect data **at rest**. Once the server has decrypted your order, TLS's job is over; protecting the database is someone else's problem (C21 covers application security).
- It does not make a malicious site safe. A phishing site can have a perfectly valid certificate for its own phishing domain. The padlock means "you are talking privately to the owner of this name", not "this name is trustworthy".

### 4.2 Symmetric encryption: fast, but who gets the key?

**Encryption** turns readable data (**plaintext**) into unreadable data (**ciphertext**) using a **key**. With **symmetric** encryption the same secret key both encrypts and decrypts. Modern symmetric ciphers are extremely fast: a laptop CPU with hardware AES support encrypts gigabytes per second.

TLS 1.3 uses only **AEAD** ciphers (authenticated encryption with associated data). An AEAD cipher encrypts and, in the same operation, attaches an authentication tag, so the receiver detects any modification. This one design choice delivers both confidentiality and integrity for the bulk data. The TLS 1.3 cipher suites you will see named are:

- `TLS_AES_128_GCM_SHA256` and `TLS_AES_256_GCM_SHA384`: AES in Galois/Counter Mode, fast on CPUs with AES instructions.
- `TLS_CHACHA20_POLY1305_SHA256`: fast in software, popular on phones and small devices without AES hardware.

Symmetric encryption has one big problem: **both sides need the same secret key before they start**, and they have never met. Sending the key across the network in the clear would defeat the purpose. That is the **key exchange problem**, and public-key cryptography solves it.

### 4.3 Public-key cryptography: key pairs, signatures and key exchange

In **asymmetric** (public-key) cryptography each party has a **key pair**: a **private key** that never leaves its owner and a mathematically linked **public key** that can be given to anyone. Two operations matter for TLS.

**Digital signatures.** The owner of a private key can produce a **signature** over some data. Anyone holding the matching public key can check that the signature was made by that private key and that the data has not changed since. Nobody without the private key can forge a valid signature. In TLS, the server proves it owns the certificate's key by signing part of the handshake, and certificate authorities sign certificates. The common signature algorithms are RSA (keys of 2048 bits or more), ECDSA (elliptic-curve keys, typically on the P-256 curve) and Ed25519.

**Key exchange.** Two parties can each pick a random private value, send each other a public value, and both calculate the **same shared secret** that an eavesdropper who saw both public values cannot calculate. This is the **Diffie-Hellman** idea; the version used today runs on elliptic curves and is called **ECDHE** (elliptic-curve Diffie-Hellman, ephemeral). The most common curve is **X25519**.

An analogy, then the accurate version. Imagine two people who each mix a secret paint colour into a shared public base colour and post the mixtures to each other. Each then adds their own secret colour to the other's mixture, and both end up with the same final colour, while someone who only saw the posted mixtures cannot separate the colours to reproduce it. The real mathematics uses numbers and curve points rather than paint, and "cannot separate" means "would take an infeasible amount of computation", but the shape is the same: **public values travel, a shared secret appears at both ends, and the secret itself never crosses the network**.

"Ephemeral" means the key-exchange values are freshly generated for every connection and thrown away afterwards. That gives **forward secrecy**: if a server's long-term private key is stolen next year, recorded traffic from today still cannot be decrypted, because the per-connection secrets no longer exist anywhere. TLS 1.3 makes forward secrecy mandatory.

**What changed recently.** Large quantum computers, if they are ever built, would break today's elliptic-curve key exchange. Because an attacker could record traffic now and decrypt it later, browsers and recent TLS libraries have started using a **hybrid** key exchange that combines X25519 with a post-quantum algorithm (ML-KEM). You will see this as the group name `X25519MLKEM768` in the output of OpenSSL 3.5 and newer. Ubuntu 24.04 ships OpenSSL 3.0, which uses plain X25519; both are secure against today's attackers.

Asymmetric operations are much slower than symmetric ones, so TLS uses them only during the handshake: to agree a shared secret and to prove identity. All the data after that is protected with a fast symmetric AEAD cipher using keys derived from the shared secret. This **hybrid design** (public-key cryptography to set up, symmetric cryptography to carry the data) is the core idea of TLS.

### 4.4 Hash functions

A **cryptographic hash function** turns any amount of data into a short fixed-size value (the **digest**) such that it is infeasible to find two inputs with the same digest or to work backwards from a digest. SHA-256 produces 32-byte digests. TLS uses hashes everywhere: signatures are made over a hash of the data; the handshake keeps a running hash (the **transcript hash**) of every message so that tampering with any of them is detected; and the session keys are derived from the shared secret with a hash-based key-derivation function (HKDF). Certificate **fingerprints** (for example the value `openssl x509 -noout -fingerprint -sha256` prints) are hashes of the whole certificate and are a convenient way to say "exactly this certificate".

### 4.5 X.509 certificates: a signed statement about a public key

The key exchange gives both sides a shared secret, but with whom? An attacker in the middle could run one key exchange with you and another with the real server. To stop this, the server must prove its identity, and it does so with a **certificate**.

A **certificate** is a small signed document that says, in effect: "the public key below belongs to whoever controls these names, between these dates; signed, an authority." The format is called **X.509**. Its important fields are:

| Field | Example (from the lab) | What it is for |
|---|---|---|
| Version | 3 | All modern certificates are version 3, which allows extensions |
| Serial number | `0a:62:69:...` | Unique per issuing authority; used when revoking |
| Issuer | `O=Brewbase Lab, CN=Brewbase Lab Issuing CA 1` | Who signed this certificate |
| Validity: Not Before / Not After | `Nov 12 03:36:48 2026 GMT` to `Dec 12 03:36:48 2026 GMT` | The certificate is valid only between these instants (always in UTC) |
| Subject | `CN=shop.brewbase.test` | Who the certificate is about. CN means "common name" |
| Subject public key | EC P-256 key | The key the server will prove it owns |
| **Subject Alternative Name (SAN)** | `DNS:shop.brewbase.test` | **The names (and/or IP addresses) the certificate is valid for** |
| Basic Constraints | `CA:FALSE` | Whether this certificate may sign other certificates |
| Key Usage | `Digital Signature` | What the key may be used for (signing, certificate signing ...) |
| Extended Key Usage | `TLS Web Server Authentication` | The purpose: server authentication, client authentication, code signing ... |
| Signature | `ecdsa-with-SHA256` and the signature bytes | The issuer's signature over all of the above |

**The SAN, not the CN, decides the name.** Older tutorials put the site name only in the subject's CN. Browsers stopped accepting that years ago, and OpenSSL-based clients such as `curl` check the SAN whenever one is present. Always put every name the server answers to (for example `shop.brewbase.test` and `www.shop.brewbase.test`) in the SAN. A SAN entry may contain a **wildcard** such as `*.brewbase.test`, which matches exactly one label: it covers `shop.brewbase.test` but not `brewbase.test` itself and not `eu.shop.brewbase.test`.

A certificate contains **no private key**. It is public; servers send it to every client. The private key lives in a separate file on the server (`shop.brewbase.test.key` in the lab) and must be protected like a password.

### 4.6 Chains of trust, root and intermediate CAs, trust stores

A **certificate authority (CA)** is an organisation (or, in a lab, a key pair and a few files) whose signature clients are willing to believe. When a client receives a certificate it asks: "was this signed by someone I already trust?" Usually the answer involves several steps, a **chain of trust**:

1. The **leaf** (or end-entity) certificate is the server's own, for example `CN=shop.brewbase.test`. It is signed by an intermediate CA.
2. An **intermediate CA** certificate, for example `CN=Brewbase Lab Issuing CA 1`, carries `CA:TRUE` and is signed by the root CA.
3. The **root CA** certificate, for example `CN=Brewbase Lab Root CA`, is **self-signed**: its issuer and subject are the same. A self-signature proves nothing by itself; a root is trusted only because it is already installed in the client's **trust store**.

A **trust store** is the list of root certificates a client trusts. Each platform has its own:

| Client | Trust store |
|---|---|
| Ubuntu and Debian programs that use OpenSSL (curl, wget, Python ...) | `/etc/ssl/certs/ca-certificates.crt`, built from the `ca-certificates` package. Add your own root by copying it into `/usr/local/share/ca-certificates/` (the file name must end in `.crt`) and running `sudo update-ca-certificates` |
| Windows | The Windows certificate store (`certlm.msc` for the machine) |
| macOS | The Keychain |
| Firefox | Its own built-in store (it can optionally use the OS store) |
| Java | Its own `cacerts` file |
| Containers | Whatever `ca-certificates` package the image contains; minimal images often contain none |

Why intermediates? Root private keys are extremely valuable, so public CAs keep them offline in hardware security modules and use them only to sign a few intermediate CA certificates. The intermediates do the daily signing. If an intermediate is compromised it can be revoked and replaced without changing every trust store in the world.

**The server must send the chain.** Clients normally hold only roots. So the server must send its leaf **and every intermediate** needed to reach a root, in order: leaf first, then the intermediate that signed it, and so on. It should not send the root (the client must already have it; sending it wastes bytes and proves nothing). A file containing leaf + intermediates is usually called the **full chain** (`fullchain.pem` in Let's Encrypt's tools).

Forgetting the intermediate is the classic "works on my machine" bug. Some desktop browsers cache intermediates they have seen before, or fetch missing ones from a URL inside the certificate (the Authority Information Access extension), so the site looks fine in a browser. `curl`, Python, Java, Go programs and most API clients do not do this and fail with "unable to get local issuer certificate". Always test with a strict client.

**Answer to self-check question 3:** the browser trusts the site because the site's certificate chains to a root CA that your operating system or browser vendor decided, in advance, to include in the trust store. You delegated that decision when you installed the browser.

**Private CAs.** Organisations also run their own CAs for internal services, VPNs and device identity. A private CA is trusted only by machines whose trust store you add it to. That is exactly what you build in the lab: the Brewbase Lab Root CA is trusted by `curl --cacert root.crt` and by nothing else in the world. That is why automation in this course always uses a private CA and never real public certificates.

### 4.7 The TLS 1.3 handshake, step by step

Now the pieces fit together. After the TCP three-way handshake, a TLS 1.3 handshake takes **one round trip** before the client can send its HTTP request. Section 5 shows it as a diagram; here is what each message does.

1. **ClientHello** (client → server, readable on the wire). Contains: the TLS versions the client supports (TLS 1.3 is signalled in the `supported_versions` extension), a list of cipher suites, a random number, a **key share** (the client's ephemeral public key-exchange value for one or two likely groups such as X25519), the **SNI** (the server name it wants, for example `shop.brewbase.test`) and the **ALPN** list (the application protocols it can speak, for example `h2` and `http/1.1`). The client guesses which key-exchange group the server will accept and sends a share for it straight away; this guess is what saves a round trip compared with TLS 1.2.
2. **ServerHello** (server → client, readable). The server picks the version (1.3), one cipher suite and one key-exchange group, and sends its own key share. **At this point both sides can compute the same shared secret** (section 4.3) and derive **handshake keys** from it. Everything after ServerHello is encrypted.
3. **EncryptedExtensions** (encrypted). The rest of the server's choices, including the ALPN protocol it selected (`h2`).
4. **Certificate** (encrypted). The server's leaf certificate and the intermediates.
5. **CertificateVerify** (encrypted). A signature, made with the server's **private key**, over the transcript hash of the handshake so far. This proves the server really holds the private key matching the certificate, and binds that proof to *this* handshake, so an attacker cannot replay it.
6. **Finished** (encrypted). A keyed hash over the whole transcript, proving nothing was tampered with.
7. The client now **validates**: does the certificate chain to a trusted root? Is every certificate within its validity dates? Does a SAN match the name the client asked for? Does the CertificateVerify signature check out with the certificate's public key? If any answer is no, the client aborts with an **alert** (for example `bad_certificate` or `unknown_ca`) and the user sees an error.
8. **Client Finished** (encrypted). The client's own transcript proof. Both sides switch to **application traffic keys**, and the HTTP request flows as encrypted **application data**.
9. Afterwards the server usually sends one or more **NewSessionTicket** messages. A client that reconnects later can present a ticket to **resume** the session with less work. TLS 1.3 also allows **0-RTT** ("early data"): sending the first request together with a resumed ClientHello. 0-RTT data can be replayed by an attacker, so servers should accept it only for requests that are safe to repeat, such as a GET.

**Where each building block appears:** key exchange (the key shares in ClientHello and ServerHello) solves the key problem; the certificate and the CertificateVerify signature deliver authenticity; hashes protect the transcript and derive keys; the symmetric AEAD cipher carries all the data.

### 4.8 TLS 1.2 differences and the versions you must not use

You will still meet TLS 1.2 everywhere, and it is still acceptable when configured with modern ciphers. Differences worth knowing:

- **Two round trips** before application data instead of one, because the client waits to learn the server's choices before sending its key-exchange value.
- **The certificate is sent in the clear**, so an observer can read which certificate the server presented. In TLS 1.3 it is encrypted.
- **Optional forward secrecy.** TLS 1.2 still allows "RSA key transport", where the client encrypts the secret with the server's RSA public key. Anyone who later steals that private key can decrypt recorded sessions. Good configurations allow only `ECDHE` cipher suites.
- **Long cipher-suite names** that list every algorithm, such as `ECDHE-RSA-AES128-GCM-SHA256`, and many weak options (CBC mode, SHA-1, RC4) that must be disabled by configuration. TLS 1.3 removed all of them; only five suites exist and three are in common use.

**TLS 1.0 and 1.1 are deprecated** (formally since RFC 8996, published in 2021), and SSL 2.0 and 3.0 have been broken for much longer. Modern browsers refuse them, and Ubuntu 24.04's OpenSSL refuses them at its default security level. A server configuration should say `TLSv1.2 TLSv1.3` and nothing older. If an old device can only speak TLS 1.0, the fix is to replace or isolate the device, not to weaken the server. (You will still hear people say "SSL certificate"; it means a TLS certificate. The name outlived the protocol.)

### 4.9 SNI, ALPN and HSTS

**SNI (Server Name Indication).** One IP address often hosts many sites. Without SNI the server would not know which certificate to send, because the HTTP `Host` header only arrives after the handshake. SNI puts the wanted name in the ClientHello, and NGINX picks the `server` block whose `server_name` matches it. With `openssl s_client` you set SNI with `-servername`; `curl` takes it from the URL's host name. That is why the lab uses `curl --resolve shop.brewbase.test:8443:127.0.0.1 https://shop.brewbase.test:8443/` rather than `https://127.0.0.1:8443/`: the URL keeps the real name (so SNI and the name check use it) while `--resolve` supplies the address without needing DNS. SNI is visible to observers. The newer **Encrypted Client Hello (ECH)** extension hides it, but it needs support on both sides plus keys published in DNS, so do not expect it in internal systems yet.

**ALPN (Application-Layer Protocol Negotiation).** The client lists the application protocols it can speak and the server picks one inside the handshake, so HTTP/2 can start immediately without an extra upgrade round trip. `h2` means HTTP/2 over TLS; `http/1.1` means HTTP/1.1. HTTP/3 does not use TCP at all: it runs TLS 1.3 inside QUIC over UDP and is advertised with an `Alt-Svc` header (C04-L14). If ALPN does not agree on `h2`, clients fall back to HTTP/1.1, a common reason for "we enabled HTTP/2 but the proxy still speaks 1.1".

**HSTS (HTTP Strict Transport Security).** Even with a perfect certificate, a user who types `shop.brewbase.test` into the address bar may first be sent over plain `http://`, and an attacker on the path can intercept that first request. A site sends the response header `Strict-Transport-Security: max-age=31536000; includeSubDomains` over HTTPS to tell the browser: "for the next `max-age` seconds, only ever contact me over HTTPS, and do not let the user click through certificate warnings." Domains can also be compiled into browsers' **preload** list. HSTS is powerful and dangerous: if you enable it with a long `max-age` and later break HTTPS (or have a subdomain that only works over HTTP), browsers refuse to connect until the time runs out. Start with a short `max-age` (the lab uses 300 seconds) and raise it once you are confident.

### 4.10 Mutual TLS (concept)

In normal TLS only the server shows a certificate; the client is anonymous at the TLS layer and proves who it is later, with a password or a token inside HTTP. In **mutual TLS (mTLS)** the server also sends a CertificateRequest, and the client answers with its own certificate and a CertificateVerify signature. The server then checks the client's chain against a trust store of its own (usually a private CA).

mTLS is common between machines: service-to-service calls inside a platform, devices talking to an IoT back end, partners calling a payments API, and VPNs. Its strengths are that credentials are never sent over the wire (only signatures are) and that identity is checked before any application code runs. Its cost is certificate management for every client: issuing, rotating, revoking. Service meshes automate exactly that, issuing short-lived certificates to every workload; you will configure one in C26. For this course, remember the shape: **mTLS is the same handshake with a certificate in both directions.**

### 4.11 Public CAs, ACME and Let's Encrypt

For a public website you need a certificate from a CA that browsers already trust. **Let's Encrypt** is a free, non-profit public CA, and it popularised **ACME** (Automatic Certificate Management Environment, RFC 8555), a protocol that lets software obtain and renew certificates with no human involved. Many other CAs now speak ACME too.

An ACME client (Certbot, acme.sh, Caddy's built-in client, cert-manager in Kubernetes ...) works like this:

1. It creates an account key and asks the CA for a certificate for, say, `shop.brewbase.example`.
2. The CA sets a **challenge** to prove the client controls that name:
   - **HTTP-01:** serve a given token at `http://shop.brewbase.example/.well-known/acme-challenge/<token>` on port 80;
   - **DNS-01:** publish a given value in a TXT record `_acme-challenge.shop.brewbase.example` (the only method that can issue wildcard certificates, and it works for servers not reachable from the internet);
   - **TLS-ALPN-01:** answer a special TLS handshake on port 443.
3. The CA checks the challenge from several places on the internet, then signs the certificate.
4. The client installs the certificate and reloads the web server, and later repeats the whole process before expiry.

This is **domain validation (DV)**: the CA checks control of the name, not who the company is. Nearly all web certificates today are DV.

**What changed (DEP-73).** If you read older guides, three things are different now:

- **Expiry e-mails stopped.** Let's Encrypt stopped sending expiration reminder e-mails on 4 June 2025. Older guides that rely on "you will get an e-mail before it expires" are wrong; you must monitor expiry yourself.
- **OCSP was removed.** OCSP was a way for clients to ask a CA "is this certificate revoked?" online. Let's Encrypt stopped putting OCSP URLs in certificates from 7 May 2025 and publishes revocation information as CRLs (certificate revocation lists) instead. Guides that tell you to configure "OCSP stapling" for Let's Encrypt certificates are out of date.
- **Lifetimes are getting shorter.** Let's Encrypt certificates have long been valid for 90 days. An opt-in 45-day profile became available on 13 May 2026; the default is planned to drop to 64 days on 10 February 2027 and to 45 days on 16 February 2028. The wider industry (the CA/Browser Forum, which sets rules for all public CAs) has also agreed to shrink maximum lifetimes in stages over the next few years.

The consequence is simple: **renewal must be fully automated, and must not assume a fixed schedule.** Do not write "renew every 60 days" in a cron job; with 45-day certificates that would let them expire. Modern ACME clients support **ARI (ACME Renewal Information)**, in which the CA tells the client when it should renew (for example earlier than usual if the CA needs to revoke certificates en masse). Run the client daily, let it decide, and alert if it fails.

### 4.12 Certificate expiry as an outage cause

Expired certificates cause outages at companies of every size, and the pattern repeats: a certificate is installed by hand; the person who did it moves on; nothing reminds anyone; one day every client fails at once. Certificates fail **hard** (a client that cannot validate a certificate refuses to talk at all) and **simultaneously** (every client sees the same expiry instant).

Places certificates hide, each with its own expiry date:

- public website and API certificates, on load balancers, CDNs and ingress controllers;
- **intermediate** and even **root** certificates (a CA certificate expiring breaks every leaf under it);
- internal CA certificates for service-to-service mTLS;
- client certificates used to call partners;
- certificates inside appliances, VPN gateways, databases and message brokers;
- certificates baked into container images or mobile apps.

Defence has three layers:

1. **Automate renewal** (ACME with ARI, cert-manager in Kubernetes, your cloud provider's managed certificates).
2. **Automate deployment**: the renewed file must reach the server and the server must **reload**. A renewal job that writes a new file while NGINX keeps serving the old one from memory is a classic failure.
3. **Monitor from the outside**, the way a client sees it: connect, read the served certificate, alert well before expiry (for example at 21 days and again at 7 days). `openssl x509 -checkend <seconds>` does this in a script; monitoring systems (C25) probe endpoints and graph days-to-expiry for every certificate.

### 4.13 Decrypting your own traffic with SSLKEYLOGFILE

If TLS works, a packet capture (C04-L22) shows only encrypted records after ServerHello. Sometimes you need to see inside your own traffic, for example to check which HTTP/2 headers a client really sent. You cannot do it with the server's private key in TLS 1.3 (forward secrecy, section 4.3), but you can ask the **client** to write down the per-session secrets.

Many TLS clients (curl and Python built against OpenSSL, Firefox, Chrome) honour an environment variable called **`SSLKEYLOGFILE`**. When it is set, the client appends lines such as `CLIENT_HANDSHAKE_TRAFFIC_SECRET <client random> <secret>` to the named file. Wireshark reads that file (Preferences → Protocols → TLS → (Pre)-Master-Secret log filename) and decrypts the matching sessions in a capture.

Treat a key log like a password: anyone with the file and the capture can read the session. Use it only on your own lab traffic, delete it afterwards, and never set `SSLKEYLOGFILE` globally on a production machine.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| TLS | The protocol that gives a connection confidentiality, integrity and authenticity | SSL (its insecure predecessor; the name lives on in "SSL certificate") |
| Symmetric key | One shared secret that both encrypts and decrypts | A key pair |
| Key pair | A private key kept secret and a public key shared with anyone | A certificate (which contains only the public key) |
| ECDHE | Ephemeral elliptic-curve Diffie-Hellman key exchange; gives forward secrecy | Encrypting a key with RSA (TLS 1.2's non-forward-secret option) |
| AEAD cipher | Symmetric encryption that also detects tampering (AES-GCM, ChaCha20-Poly1305) | A hash |
| Certificate (X.509) | A CA-signed statement binding a public key to names and dates | The private key |
| SAN | Subject Alternative Name: the names a certificate is valid for | The subject CN (ignored when a SAN exists) |
| Root / intermediate CA | Self-signed trust anchor / CA certificate signed by the root that issues leaves | Leaf certificate |
| Trust store | The set of root certificates a client trusts | The server's certificate files |
| Full chain | Leaf followed by its intermediates, as the server should send them | A file that also contains the root (unnecessary) |
| SNI | The server name in the ClientHello | The HTTP `Host` header (sent later, inside the encrypted channel) |
| ALPN | Negotiation of the application protocol (`h2`, `http/1.1`) inside the handshake | HTTP upgrade headers |
| HSTS | Header telling browsers to use only HTTPS for a period | A redirect from HTTP to HTTPS (which still starts insecurely) |
| mTLS | TLS where the client also presents a certificate | Ordinary TLS with a password login |
| ACME | Protocol for automatic certificate issuance and renewal | Let's Encrypt (one CA that speaks ACME) |
| ARI | ACME Renewal Information: the CA suggests when to renew | A fixed renewal interval |

## 5. Architecture and working principles

### 5.1 The TLS 1.3 handshake

```mermaid
%% C04-D16 TLS 1.3 handshake
%% Used in: C04-L15. Alt text: Sequence diagram between a client and shop.brewbase.test. After the TCP handshake the client sends ClientHello with SNI, ALPN and a key share; the server replies with ServerHello and its key share, then encrypted EncryptedExtensions, Certificate, CertificateVerify and Finished; the client validates the chain and name, sends Finished, and encrypted HTTP requests and responses follow.
sequenceDiagram
    autonumber
    participant C as Client (curl on ubu1)
    participant S as Server (NGINX, shop.brewbase.test)
    Note over C,S: TCP three-way handshake already done (port 443)
    C->>S: ClientHello: TLS 1.3 offered, cipher suites, key share (X25519), SNI shop.brewbase.test, ALPN h2 + http/1.1
    S->>C: ServerHello: TLS 1.3 chosen, cipher suite, server key share
    Note over C,S: Both sides now compute the same shared secret and derive handshake keys
    S-->>C: EncryptedExtensions (ALPN result h2)
    S-->>C: Certificate (leaf + intermediate)
    S-->>C: CertificateVerify (signature with the server private key)
    S-->>C: Finished (proof over the whole transcript)
    Note over C: Validate chain to a trusted root, dates, SAN matches the SNI name, signature
    C-->>S: Finished
    Note over C,S: Switch to application traffic keys
    C-->>S: HTTP/2 request (encrypted application data)
    S-->>C: HTTP/2 response (encrypted) and NewSessionTicket
```

*Figure C04-D16: the TLS 1.3 handshake. Solid arrows are readable on the wire; dashed arrows are encrypted.*

1. The client opens with ClientHello, which already carries a key share, the server name (SNI) and the protocols it can speak (ALPN).
2. The server answers with ServerHello and its own key share. From here on both ends hold the same secret and everything is encrypted.
3. The server sends its remaining choices, its certificate chain, a signature proving it holds the private key, and a Finished message.
4. The client validates the chain, the dates and the name. Any failure ends the connection with an alert.
5. The client sends its Finished message, and the HTTP request follows after a single round trip of TLS.

*Alt text: Sequence diagram between a client and shop.brewbase.test. After the TCP handshake the client sends ClientHello with SNI, ALPN and a key share; the server replies with ServerHello and its key share, then encrypted EncryptedExtensions, Certificate, CertificateVerify and Finished; the client validates the chain and name, sends Finished, and encrypted HTTP requests and responses follow.*

### 5.2 The chain of trust

```mermaid
%% C04-D17 Certificate chain of trust
%% Used in: C04-L15. Alt text: The Brewbase Lab Root CA, held in the client's trust store, signs the Brewbase Lab Issuing CA 1 intermediate, which signs the shop.brewbase.test leaf. The server sends the leaf and the intermediate; the client links them to the root it already holds and then checks the validity dates and the SAN.
flowchart TB
    subgraph TS["Client trust store (installed in advance)"]
      ROOT["Root CA<br/>CN=Brewbase Lab Root CA<br/>self-signed, CA:TRUE<br/>valid 10 years"]
    end
    subgraph SENT["Sent by the server in the Certificate message (full chain)"]
      INT["Intermediate CA<br/>CN=Brewbase Lab Issuing CA 1<br/>CA:TRUE, pathlen:0<br/>valid 5 years"]
      LEAF["Leaf certificate<br/>CN=shop.brewbase.test<br/>SAN DNS:shop.brewbase.test<br/>CA:FALSE, serverAuth<br/>valid 30 days"]
    end
    ROOT -- "signs" --> INT
    INT -- "signs" --> LEAF
    LEAF -. "client checks: dates, SAN = requested name" .-> CHECK{"All checks pass?"}
    CHECK -- "yes" --> OK["Padlock: connection proceeds"]
    CHECK -- "no" --> ERR["Alert and error:<br/>expired / unknown issuer / name mismatch"]
```

*Figure C04-D17: a three-level chain of trust. The server sends what is in the lower box; the client already has what is in the upper box.*

1. The root CA's certificate is in the client's trust store before any connection happens. It signed the intermediate's certificate.
2. The intermediate signed the leaf. The server sends the leaf followed by the intermediate.
3. The client links the leaf to the intermediate (issuer name and key identifier match, signature verifies), then the intermediate to the root in its store.
4. It checks that every certificate is within its validity dates and that a SAN in the leaf matches the requested name.
5. If the intermediate is missing, the link in step 3 breaks ("unable to get local issuer certificate"); if a date is wrong, step 4 fails ("certificate has expired"); if the name is wrong, the SAN check fails.

*Alt text: The Brewbase Lab Root CA, held in the client's trust store, signs the Brewbase Lab Issuing CA 1 intermediate, which signs the shop.brewbase.test leaf. The server sends the leaf and the intermediate; the client links them to the root it already holds and then checks the validity dates and the SAN.*

**Where the work happens on a server.** NGINX loads the full-chain file and the private key into memory when it starts or reloads (`ssl_certificate` and `ssl_certificate_key`). It picks a server block by SNI, so one NGINX can serve many names with different certificates. Changing the files on disk has **no effect until NGINX reloads**, which is why renewal automation must include a reload, and why "I replaced the certificate but clients still see the old one" usually means a missing reload.

## 6. Real-world engineering examples

**The missing intermediate that only broke the mobile app.** A team moved its API to a new load balancer and uploaded only the leaf certificate. Desktop browsers kept working because they had the intermediate cached; the company's Android app and a partner's Java integration failed with chain errors. Running `openssl s_client -connect api.example:443 -servername api.example` showed a chain of depth 0 with "unable to get local issuer certificate". Uploading the full chain fixed it in minutes. The lasting fix was a deployment check that counts the certificates the endpoint serves.

**Renewed but never reloaded.** An ACME client renewed a certificate every 60 days and wrote the new files correctly. A configuration change months earlier had removed the "reload NGINX after renewal" hook. NGINX kept serving the old certificate from memory until it expired. Monitoring that only checked the file on disk said all was well; a probe that connected to the endpoint, as clients do, would have alerted three weeks earlier.

**An internal CA for service-to-service mTLS.** A platform team runs a private CA that issues 24-hour certificates to every service, renewed automatically by an agent. Because lifetimes are so short, a stolen certificate is useless by tomorrow and revocation is rarely needed. The price is that the CA and the renewal agent are now critical infrastructure: if issuance stops for a day, every service-to-service call fails. This is the trade-off C26 explores with a service mesh.

**The wildcard that did not match.** A team bought `*.brewbase.example` and pointed `eu.shop.brewbase.example` at it. Clients reported a name mismatch: a wildcard covers one label only. They added a SAN for `*.shop.brewbase.example` on a new certificate.

## 7. Technical demonstration

This demonstration builds a two-level private CA and one server certificate, then inspects and breaks it, using only `openssl`. It needs no containers, so you can follow it on `ubu1` or in the browser practice terminal.

**OS:** Ubuntu Server 24.04 (`ubu1`), Bash. **Evidence:** the outputs below were captured while writing this lesson with OpenSSL 3.5.9; Ubuntu 24.04 ships OpenSSL 3.0.13, and the few lines that differ are pointed out. Your serial numbers, keys and dates will differ.

### 7.1 A root CA, an intermediate and a leaf

```bash
mkdir -p ~/tls-demo && cd ~/tls-demo

# Root CA: a key, and a self-signed certificate valid for 10 years.
cat > root-ca.cnf <<'EOF'
[req]
prompt = no
distinguished_name = dn
x509_extensions = v3_root
[dn]
O = Brewbase Lab
CN = Brewbase Lab Root CA
[v3_root]
basicConstraints = critical, CA:TRUE
keyUsage = critical, keyCertSign, cRLSign
subjectKeyIdentifier = hash
EOF
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out root.key
openssl req -x509 -new -config root-ca.cnf -key root.key -sha256 -days 3650 -out root.crt
```

`genpkey` makes an elliptic-curve private key on the P-256 curve. `req -x509` makes a certificate instead of a request; `-config` supplies the subject and the `v3_root` extensions that mark it as a CA. Nothing is printed on success.

```bash
# Intermediate CA: its own key, a certificate signing request (CSR), signed by the root for 5 years.
cat > intermediate.ext <<'EOF'
basicConstraints = critical, CA:TRUE, pathlen:0
keyUsage = critical, keyCertSign, cRLSign
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid:always
EOF
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out intermediate.key
openssl req -new -key intermediate.key -subj "/O=Brewbase Lab/CN=Brewbase Lab Issuing CA 1" -out intermediate.csr
openssl x509 -req -in intermediate.csr -CA root.crt -CAkey root.key -CAcreateserial \
  -days 1825 -sha256 -extfile intermediate.ext -out intermediate.crt
```

```text
Certificate request self-signature ok
subject=O=Brewbase Lab, CN=Brewbase Lab Issuing CA 1
```

A **CSR** (certificate signing request) contains the public key and the requested subject, signed by the requester's private key; the CA turns it into a certificate. `pathlen:0` means this intermediate may sign leaves but not further CAs. (Older OpenSSL versions print `Signature ok` instead of `Certificate request self-signature ok`.)

```bash
# Leaf for shop.brewbase.test, signed by the intermediate, valid 30 days, with a SAN.
host=shop.brewbase.test
printf 'basicConstraints = critical, CA:FALSE\nkeyUsage = critical, digitalSignature\nextendedKeyUsage = serverAuth\nsubjectKeyIdentifier = hash\nauthorityKeyIdentifier = keyid:always\nsubjectAltName = DNS:%s\n' "$host" > "$host.ext"
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$host.key"
openssl req -new -key "$host.key" -subj "/CN=$host" -out "$host.csr"
openssl x509 -req -in "$host.csr" -CA intermediate.crt -CAkey intermediate.key -CAcreateserial \
  -days 30 -sha256 -extfile "$host.ext" -out "$host.crt"
cat "$host.crt" intermediate.crt > "$host.fullchain.crt"
openssl x509 -in "$host.crt" -noout -subject -issuer -dates -ext subjectAltName,basicConstraints,extendedKeyUsage
```

```text
subject=CN=shop.brewbase.test
issuer=O=Brewbase Lab, CN=Brewbase Lab Issuing CA 1
notBefore=Nov 12 03:36:48 2026 GMT
notAfter=Dec 12 03:36:48 2026 GMT
X509v3 Basic Constraints: critical
    CA:FALSE
X509v3 Extended Key Usage: 
    TLS Web Server Authentication
X509v3 Subject Alternative Name: 
    DNS:shop.brewbase.test
```

Use `openssl x509 -in file -noout -text` to see every field, including the public key and signature (section 4.5 lists them). The full-chain file is the leaf followed by the intermediate: exactly what NGINX's `ssl_certificate` should point to.

**Git Bash note:** on Windows Git Bash, prefix commands that use `-subj "/..."` with `MSYS_NO_PATHCONV=1`, or Git Bash rewrites the subject as a Windows path. Not needed on Ubuntu.

### 7.2 Verify the chain, then break it three ways

```bash
openssl verify -CAfile root.crt -untrusted intermediate.crt -verify_hostname shop.brewbase.test shop.brewbase.test.crt
openssl verify -CAfile root.crt shop.brewbase.test.crt
openssl verify -CAfile root.crt -untrusted intermediate.crt -verify_hostname api.brewbase.test shop.brewbase.test.crt
```

```text
shop.brewbase.test.crt: OK
CN=shop.brewbase.test
error 20 at 0 depth lookup: unable to get local issuer certificate
error shop.brewbase.test.crt: verification failed
CN=shop.brewbase.test
error 62 at 0 depth lookup: hostname mismatch
error shop.brewbase.test.crt: verification failed
```

`-CAfile` is the trust store for this one command (only our root). `-untrusted` supplies intermediates that may be used to build the chain but are not trusted on their own; this is the role the server's Certificate message plays. Without it, error 20 appears: **the incomplete-chain symptom**. Asking for the wrong name gives error 62, **name mismatch**. An expired leaf gives error 10, `certificate has expired`; the lab's fault script makes one with `openssl ca -startdate ... -enddate ...` dated in the past, and you will see that error there.

To ask "will this certificate still be valid in 7 days?" in a script:

```bash
openssl x509 -in shop.brewbase.test.crt -noout -checkend 604800; echo "exit code $?"
```

```text
Certificate will not expire
exit code 0
```

604,800 seconds is 7 × 24 × 3,600. Exit code 0 means valid for at least that long, 1 means it expires within the window (or already has).

### 7.3 A real handshake: chain, SNI and ALPN with s_client

`openssl s_server` is a tiny test TLS server. Start it in the background, then connect with `s_client`:

```bash
openssl s_server -accept 127.0.0.1:18443 -cert shop.brewbase.test.crt -key shop.brewbase.test.key \
  -cert_chain intermediate.crt -alpn h2,http/1.1 -www -naccept 1 >/dev/null 2>&1 &
sleep 1
echo | openssl s_client -connect 127.0.0.1:18443 -servername shop.brewbase.test \
  -CAfile root.crt -verify_hostname shop.brewbase.test -alpn h2 -keylogfile keys.log 2>&1 \
  | grep -E '^depth|^ [0-9] s:|^Verifi|^Protocol|Cipher is|^ALPN|group|Temp Key'
```

```text
depth=2 O=Brewbase Lab, CN=Brewbase Lab Root CA
depth=1 O=Brewbase Lab, CN=Brewbase Lab Issuing CA 1
depth=0 CN=shop.brewbase.test
 0 s:CN=shop.brewbase.test
 1 s:O=Brewbase Lab, CN=Brewbase Lab Issuing CA 1
Negotiated TLS1.3 group: X25519MLKEM768
Verification: OK
Verified peername: shop.brewbase.test
New, TLSv1.3, Cipher is TLS_AES_256_GCM_SHA384
Protocol: TLSv1.3
ALPN protocol: h2
```

Reading it from the top:

- `depth=2/1/0` lines show the chain the client built: root (from `-CAfile`), intermediate and leaf (both sent by the server). The numbered `0 s:` and `1 s:` lines are what the **server sent**: two certificates, leaf first. That is a correct full chain.
- `-servername` set the SNI; `Verified peername` confirms the SAN matched it.
- The protocol is TLS 1.3 with an AES-GCM AEAD suite; ALPN agreed on `h2`.
- The key-exchange group line differs by version: OpenSSL 3.5 prints `Negotiated TLS1.3 group: X25519MLKEM768` (hybrid post-quantum); Ubuntu 24.04's OpenSSL 3.0 prints `Server Temp Key: X25519, 253 bits`.

Useful extra flags: `-showcerts` prints every certificate the server sent in PEM form (count the `BEGIN CERTIFICATE` lines to count the chain); `-verify_return_error` makes `s_client` stop at the first verification error; `-tls1_2` or `-tls1_3` forces a version.

The `keys.log` file now holds the session secrets:

```bash
cut -c1-48 keys.log
```

```text
# SSL/TLS secrets log file, generated by OpenSSL
SERVER_HANDSHAKE_TRAFFIC_SECRET ded7b7eea652d1265
EXPORTER_SECRET ded7b7eea652d1265c8e685c4a8318dfb
SERVER_TRAFFIC_SECRET_0 ded7b7eea652d1265c8e685c4
CLIENT_HANDSHAKE_TRAFFIC_SECRET ded7b7eea652d1265
CLIENT_TRAFFIC_SECRET_0 ded7b7eea652d1265c8e685c4
```

These five secrets are what Wireshark needs to decrypt a TLS 1.3 session (section 4.13). `curl` writes the same format when `SSLKEYLOGFILE` is set.

### 7.4 What a broken server looks like to a client

Serving a leaf **without** its intermediate gives, from `s_client -verify_return_error`:

```text
depth=0 CN=shop.brewbase.test
verify error:num=20:unable to get local issuer certificate
```

and the chain section lists only `0 s:CN=shop.brewbase.test`. Python's `ssl` module reports a wrong name like this (captured during authoring):

```text
SSLCertVerificationError [SSL: CERTIFICATE_VERIFY_FAILED] certificate verify failed: Hostname mismatch, certificate is not valid for 'api.brewbase.test'.
```

`curl` reports the same three faults as `curl: (60) SSL certificate problem: unable to get local issuer certificate`, `curl: (60) SSL certificate problem: certificate has expired` and `curl: (60) SSL: no alternative certificate subject name matches target host name 'api.brewbase.test'`. (These `curl` messages are what curl 8 with OpenSSL prints; they were not captured on `ubu1` while writing this lesson.) Exit code 60 always means "the peer's certificate could not be verified". **Never fix it with `curl -k`**: `-k` turns verification off, which removes authenticity entirely.

Clean up: `cd ~ && rm -r ~/tls-demo`.

## 8. Hands-on lab

**Lab:** C04-LAB15 — *Customers see "Your connection is not private"*

**Location:** `labs/LAB15_Customers_See_Your_Connection_Is_Not_Private/`

**Scenario.** On a Saturday morning, Brewbase customers start reporting that their browser shows "Your connection is not private" (Chrome) or "Warning: Potential Security Risk Ahead" (Firefox). The operations team can reach the site, but only because they clicked through the browser warning. You have been paged.

**What you will do.**

1. Run `setup.sh` to start NGINX serving the Brewbase shop on port 443 with a misconfigured certificate (self-signed, missing intermediate, or expired — the script randomises the fault).
2. Use `openssl s_client` and `curl` to diagnose which certificate problem is active.
3. Run `break.sh` to understand the fault scenario.
4. Fix the certificate configuration by creating a proper three-level chain (root CA, intermediate CA, leaf certificate) with `openssl` and updating the NGINX container.
5. Run `check.sh` to confirm all checks pass.
6. Run `cleanup.sh` to remove lab containers and certificates.

**Key tools:** `openssl s_client -connect`, `openssl verify`, `openssl x509 -noout -dates`, `curl --cacert`.

## 9. Common mistakes and troubleshooting

| Symptom | Root cause | Fix |
|---------|-----------|-----|
| `unable to get local issuer certificate` | Intermediate CA certificate missing from the bundle served by NGINX | Concatenate leaf + intermediate into one `.pem` file; set that as `ssl_certificate` |
| `certificate has expired` | Leaf certificate `notAfter` date is in the past | Renew the certificate; check with `openssl x509 -noout -dates -in cert.pem` |
| `hostname mismatch` / `no alternative certificate subject name matches` | Certificate's SAN does not include the hostname the client is connecting to | Reissue with correct `subjectAltName`; never rely on `commonName` alone |
| `self-signed certificate` | Certificate is signed by itself, not by a CA in the client trust store | Add the root CA to the OS/browser trust store, or obtain a publicly trusted certificate |
| `unable to verify the first certificate` | Root CA is not in the client's trust store | Install the root CA cert with `update-ca-certificates` on Linux, or pass `--cacert` to curl |
| Port 443 connection times out | NGINX not listening on 443, or firewall blocking the port | Check `ss -tlnp | grep 443`; verify `ufw` / `iptables` rules |
| `no protocols available` / `protocol version` error | Client requires TLS 1.3 but server is configured for TLS 1.0/1.1 | Set `ssl_protocols TLSv1.2 TLSv1.3;` in `nginx.conf`; rebuild OpenSSL if needed |

## 10. Best practices

- **Automate certificate renewal.** Use an ACME client (Certbot, acme.sh) so certificates renew before they expire. Manual renewal is a Saturday morning incident waiting to happen.
- **Always serve a full chain.** Concatenate the leaf certificate followed by all intermediates into one file. Omitting the intermediate forces every client to do an AIA chase — many mobile clients cannot do this at all.
- **Prefer TLS 1.3; accept TLS 1.2 as a minimum.** Disable TLS 1.0 and 1.1 everywhere. TLS 1.3 eliminates many legacy vulnerabilities and reduces the handshake to one round trip.
- **Configure HSTS.** `Strict-Transport-Security: max-age=31536000; includeSubDomains` tells compliant browsers never to connect over plain HTTP. Submit to the HSTS preload list once you are confident in HTTPS.
- **Monitor certificate expiry.** Alert when fewer than 30 days remain. At 7 days, page the on-call engineer. Use `openssl x509 -noout -enddate` in a cron job or a monitoring agent.
- **Use modern cipher suites.** Follow the Mozilla SSL Configuration Generator's "modern" or "intermediate" profile. Avoid RC4, 3DES, and export-grade suites.
- **Enable OCSP stapling.** `ssl_stapling on; ssl_stapling_verify on;` lets NGINX cache and serve the certificate revocation status, removing a round trip for the client and protecting privacy.

## 11. Knowledge check

**Q1.** What does TLS 1.3 use to authenticate the server to the client during the handshake?

a) A pre-shared symmetric key exchanged out of band
b) The server's certificate and a signature made with the corresponding private key *
c) A Diffie-Hellman parameter file stored on disk
d) The session ID from a prior TLS 1.2 connection

**Q2.** What information belongs in the Subject Alternative Name (SAN) extension of a certificate?

a) The certificate's validity period (not-before and not-after dates)
b) The list of DNS names and IP addresses the certificate is valid for *
c) The name of the intermediate CA that signed the certificate
d) The key usage flags (digitalSignature, keyEncipherment)

**Q3.** `openssl s_client -connect shop.brewbase.test:443` output shows `depth=0 CN=shop.brewbase.test`. What does `depth=0` tell you?

a) The certificate has zero days remaining before expiry
b) Only the leaf certificate was presented; no intermediate was sent *
c) The connection was established without verifying the certificate chain
d) The root CA is at position 0 in the system trust store

**Q4.** Why are 90-day certificate lifetimes safer than 2-year lifetimes?

a) Shorter lifetimes force stronger key sizes
b) They reduce the window in which a compromised private key can be misused *
c) ACME clients can only issue certificates valid for up to 90 days
d) Browsers reject certificates with lifetimes longer than 90 days

**Q5.** What does ALPN (Application-Layer Protocol Negotiation) negotiate during the TLS handshake?

a) The TLS protocol version to use (1.2 or 1.3)
b) The cipher suite for the session
c) The application protocol (e.g. `http/1.1` vs `h2`) *
d) Whether to use session tickets or session IDs for resumption

**Q6.** What does an HSTS header tell the browser?

a) That the server supports both HTTP and HTTPS
b) That the server's certificate is pinned to a specific public key
c) That the browser must use HTTPS for all future requests to this origin for the specified duration *
d) That HTTP requests will be redirected with a 301

**Q7.** You serve only the leaf certificate from NGINX, omitting the intermediate. What error will a client that does not cache certificates likely receive?

a) `certificate has expired`
b) `hostname mismatch`
c) `unable to get local issuer certificate` *
d) `self-signed certificate`

**Q8.** Which command checks when a certificate file expires without connecting to a server?

a) `openssl s_client -connect host:443 -showcerts`
b) `openssl x509 -noout -enddate -in cert.pem` *
c) `openssl verify -CAfile root.pem cert.pem`
d) `curl -I --head https://host/`

## 12. Practical assignment

### Goal

Build a three-level certificate chain (root CA, intermediate CA, leaf certificate) for Brewbase, serve it from NGINX in Docker, and verify the chain with `openssl s_client` and `curl`.

### Environment

`ubu1` with Docker Engine, OpenSSL 3, and curl. Work in `~/tls-chain-lab/`.

### Steps

1. **Create the root CA.** Generate a 4096-bit RSA key and a self-signed root certificate valid for 3650 days with `openssl req -x509 -newkey rsa:4096 -keyout root-ca.key -out root-ca.crt -days 3650 -subj "/CN=Brewbase Root CA"`. Mark it as a CA in the basic constraints extension.

2. **Create the intermediate CA.** Generate a key and CSR for `Brewbase Intermediate CA`. Sign it with the root CA, setting `pathLenConstraint=0` so the intermediate cannot itself sign further CAs.

3. **Create the leaf certificate.** Generate a key and CSR for `shop.brewbase.test`. Sign it with the intermediate CA for 90 days. Include the SAN extension `DNS:shop.brewbase.test,DNS:www.brewbase.test`.

4. **Build the chain bundle.** Concatenate `leaf.crt` and `intermediate.crt` into `fullchain.pem` (leaf first). Do not include the root CA in the bundle.

5. **Configure NGINX.** Write a minimal `nginx.conf` with a `server` block on port 443 setting `ssl_certificate /certs/fullchain.pem` and `ssl_certificate_key /certs/leaf.key`. Mount the certificates into an `nginx:stable-alpine` container.

6. **Verify with `openssl s_client`.** Run `openssl s_client -connect localhost:443 -CAfile root-ca.crt -verify_return_error`. Confirm `depth=2` for the root, `depth=1` for the intermediate, `depth=0` for the leaf and `Verify return code: 0 (ok)`.

7. **Verify with `curl`.** Run `curl --cacert root-ca.crt https://shop.brewbase.test/`. Confirm HTTP 200 with no SSL errors.

### Acceptance criteria

- `openssl s_client` output shows three depth levels (0, 1, 2) and `Verify return code: 0 (ok)`.
- `curl --cacert root-ca.crt https://shop.brewbase.test/` returns 200 with no errors.
- `curl https://shop.brewbase.test/` (without `--cacert`) returns `curl: (60)`, confirming the root is not in the system trust store.
- `openssl x509 -noout -ext subjectAltName -in leaf.crt` shows both `shop.brewbase.test` and `www.brewbase.test`.

## 13. Lesson summary

TLS protects data in transit by combining asymmetric cryptography (for authentication and key exchange) with symmetric encryption (for bulk data). The TLS 1.3 handshake completes in one round trip: the client sends a `ClientHello` with supported cipher suites and a Diffie-Hellman key share; the server responds with its certificate, a signature, and its own key share; both sides derive symmetric keys without ever transmitting a secret.

Certificates bind a public key to an identity and are signed by a Certificate Authority. A certificate chain links the leaf certificate (presented by the server) through one or more intermediate CAs up to a root CA in the client's trust store. The chain must be complete and each certificate must be valid, unexpired, and correctly scoped.

Common operational errors—missing intermediates, expired certificates, hostname mismatches, and untrusted root CAs—produce specific error codes that `openssl s_client` and `curl` report. Learning to read those codes turns a "not private" alert into a five-minute diagnosis.

Best practice is to automate certificate renewal (ACME/Let's Encrypt), serve full chains, enforce TLS 1.2 as a minimum, enable HSTS, and monitor expiry proactively. Manual certificate management is the root cause of most real-world TLS incidents.

## 14. Further learning

- **Let's Encrypt** — https://letsencrypt.org/docs/ — free, automated, publicly trusted certificates; the ACME protocol reference.
- **Mozilla Observatory / SSL Configuration Generator** — https://ssl-config.mozilla.org/ — generates NGINX, Apache, and HAProxy TLS configuration for modern, intermediate, and old profiles.
- **OpenSSL cookbook** (Ivan Ristić, free PDF) — https://www.feistyduck.com/library/openssl-cookbook/ — a practical reference for the `openssl` command-line tool covering key generation, CSRs, certificate inspection, and trust chains.
- **RFC 8446 — The Transport Layer Security (TLS) Protocol Version 1.3** — https://www.rfc-editor.org/rfc/rfc8446 — the normative specification; sections 2 and 4 give a readable overview of the handshake.
