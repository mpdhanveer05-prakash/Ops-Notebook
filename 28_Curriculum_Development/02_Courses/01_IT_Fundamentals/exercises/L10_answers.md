# C01-L10 Knowledge check: answers

1. **c) The same program can be a server to one program and a client of another.** Client and server are roles in a conversation. The Brewbase web server is a server to browsers and a client of the orders API. (a) is wrong: a laptop can run a server program. (b) is reversed: the client always starts. (d) is wrong: servers act as clients all the time, for example when an API queries a database.

2. **b) The program (service) on the computer.** The hostname (turned into an IP address by DNS) chooses the computer; the port chooses which listening program on it receives the connection. Without `:8443` the browser would use 443, the default for `https`. The resolver (c) is chosen by the operating system's settings, not by the URL, and encryption (d) is negotiated by TLS.

3. **Any two of these differences, each with a consequence:**
   - *It is distributed, not one book:* each organisation runs the authoritative servers for its own names, and resolvers walk a hierarchy (root → top-level domain → authoritative). Consequence: a failure of one organisation's DNS servers makes only *its* names unresolvable, and a resolver problem at an internet provider can affect only that provider's customers.
   - *Answers are cached for a TTL:* consequence: changes are not instant; after a move, some clients use the old address until their cached answer expires, so plan TTLs before changes.
   - *There is a local layer before DNS:* the hosts file and the operating system's cache. Consequence: one machine can resolve a name differently from everyone else (a forgotten hosts-file entry is a classic "works only on my machine").
   - *One name can return different or several answers:* consequence: two users can legitimately be sent to different servers, so "it works for me" proves little.

4. **Name resolution (DNS) has most likely failed, not the servers.** "This site can't be reached" for a name, while the shop answers on its IP address and the API is healthy, means clients cannot turn `shop.brewbase.example` into `203.0.113.10`. Check first whether the name resolves, from outside the data centre: for example `socket.gethostbyname('shop.brewbase.example')` in Python (or `nslookup`/`dig`, C04). Then check the DNS record itself (deleted, wrong address, expired domain) and whether customers might have cached an old answer.

5. **A stateful server remembers information about a client between requests in its own memory, so the client's next request must return to that same server; a stateless server remembers nothing between requests, so any copy can answer any request** (the request carries or points to everything needed). In Brewbase, **the data tier (PostgreSQL)** should hold the state (orders, menu, sessions if stored), because it is designed to keep data safely on disk and share it among many clients; the web and orders-API tiers should be stateless so they can be restarted, replaced and run as several copies behind a load balancer.

6. **b) Distributing a large free software download to a million people at once.** Every downloader can also upload pieces to others, so capacity grows with demand and the publisher's servers are not overwhelmed. The other three need one trusted owner and one correct record (payments, the official menu, password checks), which is what client-server provides.

7. **The browser already had a copy of `logo.svg` and asked the server whether it had changed; the server answered `304 Not Modified` without sending the file again.** Only the response headers crossed the network (0.3 kB transferred), while the image the browser used is its cached 12 kB copy (the Size column). Repeat visits are faster for exactly this reason; tick **Disable cache** to see a first visit instead.

8. **Two options:**
   - *Scale up:* move the orders API to a bigger machine with more CPU. Quick, but limited by the largest machine, often needs downtime, and it remains a single point of failure.
   - *Scale out:* run several copies of the orders API behind a load balancer that spreads requests across them and skips unhealthy copies.

   **Recommendation: scale out** (perhaps after a short-term scale-up), because it has no fixed ceiling and also removes the single point of failure. **Precondition:** the orders API must be **stateless**: no orders, baskets or sessions kept in one copy's memory; all of it in the database (or a shared cache), so any copy can answer any request. The database must also be able to handle the extra connections (C01-L15).

9. **The web server answered the browser** (the browser only ever talks to the first tier); it forwarded the request to the **orders API (application tier)**, which queried the **database (data tier)**. The 900 ms of Waiting covers everything that happened behind the web server, so it may be slow application code, a slow database query, or both; the browser cannot tell which. The database does not appear in the Network tab because the browser never talks to it: only the application tier does, on the server side. To find out which tier was slow you need the servers' own logs or metrics (C25).
